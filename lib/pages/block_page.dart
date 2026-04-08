
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Text;
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../models/block_model.dart' as model;
import '../models/idea_folder_model.dart';
import 'package:flutter/services.dart'; // For Clipboard
import '../services/block_service.dart';
import '../services/focus_service.dart';
import '../services/export_service.dart';
import '../services/biometric_service.dart';
import '../widgets/block_card.dart';
import '../widgets/block_editor.dart';
import '../widgets/block_outliner_item.dart';
import '../widgets/block_content_widget.dart';
import '../widgets/idea_playlist_item.dart';
import '../widgets/sample_item.dart';
import '../widgets/idea_dashboard_bar.dart';
import '../widgets/idea_stats_header.dart';
import '../widgets/creditors_module.dart';
import '../widgets/debts_module.dart';
import '../widgets/appointment_tile.dart';
import '../widgets/add_appointment_dialog.dart';
import '../widgets/modules/checklist_module_widget.dart';
import '../widgets/global_bottom_input_field.dart';
import '../widgets/green_dot_menu.dart';
import 'idea_detail_page.dart';
import 'folder_detail_screen.dart'; // We will create this
import 'dart:async'; // 🔹 Import dart:async pour les Timers
import 'dart:io';
import '../widgets/audio_recorder_toolbar.dart';

class BlockPage extends StatefulWidget {
  final String blockId;
  final model.Block? initialBlock;
  final String? initialSearchQuery;

  const BlockPage({
    super.key,
    required this.blockId,
    this.initialBlock,
    this.initialSearchQuery,
  });

  @override
  State<BlockPage> createState() => _BlockPageState();
}

class _BlockPageState extends State<BlockPage> {
  final TextEditingController _quickInputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  model.BlockType _selectedQuickType = model.BlockType.note;
  
  // QuillController cache — controllers survive widget rebuilds, preventing style loss
  final Map<String, QuillController> _controllersCache = {};
  final Map<String, StreamSubscription> _changeSubscriptions = {};
  bool _showMediaToolbar = false; // New state for contextual media toolbar
  bool _isRecordingMode = false;

  model.Block? _block;
  List<model.Block>? _children;
  List<model.Block> _visibleChildren = [];
  bool _isReordering = false;
  int _draggingIndex = -1;
  bool _isLoading = true;
  bool _hasInitialFocus = false;
  late final BlockService _blockService;
  
  // Idea Module Filter State
  int? _activeIdeaFilter; // null = show all, 0 = en attente, 1 = en cours, 3 = terminée

  @override
  void initState() {
    super.initState();
    BiometricService.isInsideSecureZone = true; // 🔓 Disable app lock inside
    
    _block = widget.initialBlock;
    _blockService = context.read<BlockService>();
    
    // Check if we came from global search
    if (widget.initialSearchQuery != null && widget.initialSearchQuery!.trim().isNotEmpty) {
      _isSearching = true;
      _searchQuery = widget.initialSearchQuery!;
      _searchController.text = _searchQuery;
    }

    // Load initial data
    _loadData();
    // Listen for updates
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _blockService.addListener(_onDataChanged);
    });
  }

  // Search State
  bool _isSearching = false;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    BiometricService.isInsideSecureZone = false; // 🔒 Re-enable app lock on exit

    _blockService.removeListener(_onDataChanged);
    // Flush all pending changes on page exit
    _changeSubscriptions.values.forEach((s) => s.cancel());
    _controllersCache.values.forEach((c) => c.dispose());
    _controllersCache.clear();
    _changeSubscriptions.clear();
    _quickInputController.dispose();
    _inputFocusNode.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Returns a cached QuillController for [block], creating one if needed.
  /// The controller's document.changes stream is listened to for aggressive autosave.
  QuillController _getOrCreateController(model.Block block) {
    if (_controllersCache.containsKey(block.id)) {
      return _controllersCache[block.id]!;
    }
    Document doc;
    try {
      doc = Document.fromJson(jsonDecode(block.content));
    } catch (_) {
      doc = Document()..insert(0, block.content.isEmpty ? '' : block.content);
    }
    final controller = QuillController(
      document: doc,
      selection: const TextSelection.collapsed(offset: 0),
    );
    // Aggressive 500ms debounce save — survives rebuilds since listener is here
    Timer? debounce;
    _changeSubscriptions[block.id] = controller.document.changes.listen((_) {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 500), () {
        if (!mounted) return;
        final json = jsonEncode(controller.document.toDelta().toJson());
        _blockService.updateBlockContent(block.id, json);
      });
    });
    _controllersCache[block.id] = controller;
    return controller;
  }

  void _onDataChanged() {
    if (!mounted || _isReordering) return; // Prevent external data from interrupting local drag animation
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    try {
      final results = await Future.wait([
        _blockService.getBlock(widget.blockId),
        _blockService.getChildren(widget.blockId),
      ]);
      
      if (mounted) {
        setState(() {
          _block = results[0] as model.Block?;
          _children = results[1] as List<model.Block>?;
          
          // Apply LIFO Pinning Sort for the initial view
          if (_children != null) {
            final rawVisible = _children!.where((b) => !b.isDeleted).toList();
            _visibleChildren = List<model.Block>.from(rawVisible)
              ..sort((a, b) {
                if (a.pinnedAt != null && b.pinnedAt != null) {
                  return b.pinnedAt!.compareTo(a.pinnedAt!);
                } else if (a.pinnedAt != null) {
                  return -1;
                } else if (b.pinnedAt != null) {
                  return 1;
                } else {
                  return 0;
                }
              });
          }
          
          _isLoading = false;
        });
        
        // Auto-scroll to matched search query if passed from Omni-Search
        if (_isSearching && _searchQuery.isNotEmpty && _children != null) {
          Future.delayed(const Duration(milliseconds: 300), () {
            if (mounted) {
              _scrollToFirstMatch(_searchQuery, _children!);
            }
          });
        }
        
        if (!_hasInitialFocus && _block != null && _block!.layoutMode == 'checklist_focus') {
          _hasInitialFocus = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _inputFocusNode.canRequestFocus) {
              _inputFocusNode.requestFocus();
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _submitBlock(String pageParentId) {
    final text = _quickInputController.text.trim();
    if (text.isNotEmpty) {
      final targetParentId = pageParentId;
      context.read<BlockService>().createBlock(text, parentId: targetParentId, type: model.BlockType.note).then((newId) {
         if(mounted) setState(() {}); 
      });
      _quickInputController.clear();
      _inputFocusNode.requestFocus();
    }
  }

  void _initiateCreation(model.BlockType type) {
    setState(() {
      _selectedQuickType = type;
    });
    Future.delayed(const Duration(milliseconds: 50), () {
      if(mounted) _inputFocusNode.requestFocus();
    });
  }

  // _getPlainText removed in favor of BlockService.getPlainText

  void _copyAllContent(BuildContext context, model.Block block, List<model.Block> children) {
    final StringBuffer buffer = StringBuffer();
    buffer.writeln(BlockService.getPlainText(block.content));
    for (final child in children) {
      if (!child.isDeleted) {
        buffer.writeln(BlockService.getPlainText(child.content));
      }
    }
    Clipboard.setData(ClipboardData(text: buffer.toString())).then((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contenu copié dans le presse-papiers')),
      );
    });
  }

  void _scrollToFirstMatch(String query, List<model.Block> children) {
    if (query.isEmpty) return;
    final lowerCaseQuery = query.toLowerCase();
    int? firstMatchIndex;

    // Check root block first
    if (_block != null && BlockService.getPlainText(_block!.content).toLowerCase().contains(lowerCaseQuery)) {
      firstMatchIndex = 0; // Root block is the first item in the list conceptually
    } else {
      // Check children
      for (int i = 0; i < children.length; i++) {
        if (BlockService.getPlainText(children[i].content).toLowerCase().contains(lowerCaseQuery)) {
          firstMatchIndex = i + 1; // +1 because root block is index 0
          break;
        }
      }
    }

    if (firstMatchIndex != null) {
      // Calculate the scroll position. This is a rough estimate.
      // A more precise calculation would involve knowing the exact height of each item.
      // For now, we'll just scroll to the item's approximate position.
      // Assuming an average item height of 60 pixels.
      final double offset = firstMatchIndex * 60.0; // Adjust this value as needed
      _scrollController.animateTo(
        offset,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _showCreateFolderDialog(BuildContext context) {
    final titleController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('Nouveau Dossier', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: titleController,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Nom du dossier...',
            hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
            focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.amberAccent)),
          ),
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () {
              final title = titleController.text.trim();
              if (title.isNotEmpty) {
                context.read<BlockService>().createIdeaFolder(title);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Créer', style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    if (_isLoading && _block == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_block == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text("Bloc introuvable")),
      );
    }
    
    final safeBlock = _block!;
    final allChildren = _children ?? [];
    
    final children = _children ?? [];
    
    final accentColor = safeBlock.accentColor != null ? Color(safeBlock.accentColor!) : null;

    // --- DEBT MODULE VIEW ---
    if (safeBlock.layoutMode == 'debt_list') {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: accentColor?.withOpacity(0.1),
          leading: IconButton(
            icon: Icon(LucideIcons.arrowLeft, color: accentColor), 
            onPressed: () => Navigator.of(context).pop(),
          ),
          centerTitle: true,
          title: Text(
            "Mes Dettes",
            style: TextStyle(color: accentColor, fontWeight: FontWeight.bold),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 120),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          child: DebtsModuleWidget(
            block: safeBlock,
            onUpdateContent: (id, content) {},
          ),
        ),
      );
    }

    // --- CREDITOR MODULE VIEW ---
    if (safeBlock.layoutMode == 'creditor_list') {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: accentColor?.withOpacity(0.1),
          leading: IconButton(
            icon: Icon(LucideIcons.arrowLeft, color: accentColor), 
            onPressed: () => Navigator.of(context).pop(),
          ),
          centerTitle: true,
          title: Text(
            "Créanciers",
            style: TextStyle(color: accentColor, fontWeight: FontWeight.bold),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 120),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          child: CreditorsModuleWidget(
            block: safeBlock,
            onUpdateContent: (id, content) {},
          ),
        ),
      );
    }

    // --- APPOINTMENT MODULE VIEW (RDV) ---
    if (safeBlock.layoutMode == 'appointment_list') {
      // Sort children: Urgent/Overdue first, then Future
      final now = DateTime.now();
      final sortedChildren = List<model.Block>.from(children.where((b) => !b.isDeleted));
      
      sortedChildren.sort((a, b) {
         // Extract dates
         DateTime? dateA;
         DateTime? dateB;
         if (a.metadata != null && a.metadata!['appointmentDate'] != null) {
            dateA = DateTime.tryParse(a.metadata!['appointmentDate']);
         }
         if (b.metadata != null && b.metadata!['appointmentDate'] != null) {
            dateB = DateTime.tryParse(b.metadata!['appointmentDate']);
         }
         
         // Null dates at bottom
         if (dateA == null && dateB == null) return 0;
         if (dateA == null) return 1;
         if (dateB == null) return -1;
         
         return dateA.compareTo(dateB);
      });

      return Scaffold(
        appBar: AppBar(
          backgroundColor: accentColor?.withOpacity(0.1),
          leading: IconButton(
            icon: Icon(LucideIcons.arrowLeft, color: accentColor), 
            onPressed: () => Navigator.of(context).pop(),
          ),
          centerTitle: true,
          title: Text(
            "Mes Rendez-vous",
            style: TextStyle(color: accentColor, fontWeight: FontWeight.bold),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final result = await showDialog<Map<String, dynamic>>(
              context: context,
              builder: (context) => AddAppointmentDialog(),
            );
            
            if (result != null) {
               await context.read<BlockService>().createAppointment(
                 parentId: safeBlock.id,
                 title: result['title'],
                 date: result['date'],
                 address: result['address'],
                 notes: result['notes']
               );
            }
          },
          backgroundColor: accentColor,
          label: const Text("Nouveau RDV", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          icon: const Icon(LucideIcons.calendarPlus, color: Colors.white),
        ),
        body: sortedChildren.isEmpty 
           ? Center(
               child: Column(
                 mainAxisAlignment: MainAxisAlignment.center,
                 children: [
                   Icon(LucideIcons.calendar, size: 64, color: Colors.grey.withOpacity(0.3)),
                   const SizedBox(height: 16),
                   Text("Aucun rendez-vous planifié", style: TextStyle(color: Colors.grey.withOpacity(0.5))),
                 ],
               ),
             )
           : ListView.builder(
              padding: const EdgeInsets.only(top: 16, left: 16, right: 16, bottom: 120),
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              itemCount: sortedChildren.length,
              itemBuilder: (context, index) {
                return AppointmentTile(block: sortedChildren[index]);
              },
           ),
      );
    }

    return Scaffold(
      resizeToAvoidBottomInset: true, 
      appBar: AppBar(
        // Distinguish the space with a subtle background or colored icons
        backgroundColor: accentColor?.withOpacity(0.1), 
// ... 
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: accentColor), 
          onPressed: () {
            if (_isSearching) {
              setState(() {
                _isSearching = false;
                _searchQuery = "";
                _searchController.clear();
              });
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
        title: _isSearching 
          ? TextField(
              controller: _searchController,
              autofocus: true,
              style: TextStyle(color: accentColor),
              decoration: InputDecoration(
                hintText: "Rechercher...",
                hintStyle: TextStyle(color: accentColor?.withOpacity(0.5)),
                border: InputBorder.none,
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
                if (value.isNotEmpty) {
                  _scrollToFirstMatch(value, children);
                }
              },
            )
          : (safeBlock.parentId != null && safeBlock.parentId != 'root'
            ? FutureBuilder<model.Block?>( 
                future: context.read<BlockService>().getBlock(safeBlock.parentId!),
                builder: (context, snapshot) {
                  if (snapshot.hasData && snapshot.data != null) {
                    final parentTitle = BlockService.getPlainText(snapshot.data!.content);
                    return GestureDetector(
                      onTap: () {
                         Navigator.of(context).pop();
                      },
                      child: Column(
                        children: [
                          Text(
                            'Retour à',
                            style: TextStyle(fontSize: 10, color: Colors.grey),
                          ),
                          Text(
                            parentTitle,
                            style: TextStyle(fontSize: 14, color: accentColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              )
            : Text( 
                BlockService.getPlainText(safeBlock.content),
                style: TextStyle(fontWeight: FontWeight.bold, color: accentColor),
              )),
        centerTitle: true,
        actions: [
           // SEARCH ICON
           IconButton(
             icon: Icon(_isSearching ? LucideIcons.x : LucideIcons.search, color: accentColor),
             tooltip: _isSearching ? "Fermer la recherche" : "Rechercher",
             onPressed: () {
               setState(() {
                 _isSearching = !_isSearching;
                 if (!_isSearching) {
                   _searchQuery = "";
                   _searchController.clear();
                 }
               });
             },
           ),
           if (!_isSearching)
             IconButton(
               icon: Icon(LucideIcons.copy, color: accentColor),
               tooltip: "Copier tout le contenu",
               onPressed: () => _copyAllContent(context, safeBlock, children),
             ),
        ],
      ),
      body: GestureDetector(
        onTap: () {
          context.read<FocusService>().setFocus(safeBlock.id);
        },
        behavior: HitTestBehavior.translucent,
        child: (safeBlock.layoutMode == 'checklist_focus')
            ? SafeArea(
                child: Column(
                  children: [
                    // 1. ROOT TITLE (Header)
                    BlockContentWidget(
                      block: safeBlock,
                      isExpanded: false, 
                      showChevron: false,
                      isRoot: true,
                      hideChecklist: true,
                    ),
                    // 2. THE CHECKLIST MODULE (Expanded Scrollable)
                    Expanded(
                      child: ChecklistModuleWidget(
                        blockId: safeBlock.id,
                        items: safeBlock.checklist ?? [],
                        isZoomed: true,
                        accentColor: safeBlock.accentColor,
                      ),
                    ),
                    // 3. FIXED BOTTOM INPUT (Footer)
                    _buildQuickInput(context, safeBlock.id, layoutMode: safeBlock.layoutMode),
                  ],
                ),
              )
            : Stack(
                children: [
                  // 1. FULL SCREEN SCROLLABLE LIST
                  Positioned.fill(
                    child: Builder(
                      builder: (context) {
                        // Apply LIFO Pinning Sort
                        final rawVisible = children.where((b) => !b.isDeleted).toList();
                        
                        // Apply Idea Filter if in idea_playlist mode
                        final filteredChildren = (safeBlock.layoutMode == 'idea_playlist' && _activeIdeaFilter != null)
                            ? rawVisible.where((b) => b.ideaStatus == _activeIdeaFilter).toList()
                            : rawVisible;
                        
                        final visibleChildren = List<model.Block>.from(filteredChildren)
                          ..sort((a, b) {
                            if (a.pinnedAt != null && b.pinnedAt != null) {
                              return b.pinnedAt!.compareTo(a.pinnedAt!);
                            } else if (a.pinnedAt != null) {
                              return -1;
                            } else if (b.pinnedAt != null) {
                              return 1;
                            } else {
                              return 0;
                            }
                          });
                        
                        // Calculate Idea Stats for Dashboard
                        final isIdeaModule = safeBlock.layoutMode == 'idea_playlist';
                        final pendingCount = isIdeaModule ? rawVisible.where((b) => b.ideaStatus == 0).length : 0;
                        final inProgressCount = isIdeaModule ? rawVisible.where((b) => b.ideaStatus == 1).length : 0;
                        final doneCount = isIdeaModule ? rawVisible.where((b) => b.ideaStatus == 3).length : 0;
                        
                        return CustomScrollView(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                          slivers: [
                            // Idea Dashboard Bar (only for idea_playlist mode)
                            if (isIdeaModule)
                              SliverToBoxAdapter(
                                child: IdeaDashboardBar(
                                  pendingCount: pendingCount,
                                  inProgressCount: inProgressCount,
                                  doneCount: doneCount,
                                  activeFilter: _activeIdeaFilter,
                                  onFilterChanged: (newFilter) {
                                    setState(() {
                                      _activeIdeaFilter = newFilter;
                                    });
                                  },
                                ),
                              ),
                            SliverReorderableList(
                              itemCount: visibleChildren.length + 1,
                              onReorder: (int oldIndex, int newIndex) {
                                if (oldIndex == 0 || newIndex == 0) return;

                                final int adjustedOld = oldIndex - 1;
                                final int adjustedNew = (oldIndex < newIndex) ? newIndex - 2 : newIndex - 1;

                                setState(() {
                                  final item = visibleChildren.removeAt(adjustedOld);
                                  visibleChildren.insert(adjustedNew, item);
                                  _visibleChildren = visibleChildren;
                                });

                                context.read<BlockService>().reorderChildren(safeBlock.id, adjustedOld, adjustedNew);
                              },
                              onReorderStart: (index) {
                                HapticFeedback.mediumImpact();
                                setState(() {
                                  _isReordering = true;
                                  _draggingIndex = index;
                                });
                              },
                              onReorderEnd: (index) {
                                setState(() {
                                  _isReordering = false;
                                  _draggingIndex = -1;
                                });
                              },
                              proxyDecorator: (Widget child, int index, Animation<double> animation) {
                                return AnimatedBuilder(
                                  animation: animation,
                                  builder: (context, _) {
                                    final double elevation = Tween<double>(begin: 0, end: 10).evaluate(
                                      CurvedAnimation(parent: animation, curve: Curves.easeInOut),
                                    );
                                    final double scale = Tween<double>(begin: 1.0, end: 1.02).evaluate(
                                      CurvedAnimation(parent: animation, curve: Curves.easeInOut),
                                    );
                                    return Transform.scale(
                                      scale: scale,
                                      child: Opacity(
                                        opacity: 0.88,
                                        child: Material(
                                          elevation: elevation,
                                          borderRadius: BorderRadius.circular(12),
                                          color: Colors.transparent,
                                          child: IconTheme(
                                            data: const IconThemeData(color: Colors.green),
                                            child: child,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                              itemBuilder: (context, index) {
                                if (index == 0) {
                                  return ReorderableDragStartListener(
                                    index: 0,
                                    key: const ValueKey('root_block'),
                                    child: BlockContentWidget(
                                      block: safeBlock,
                                      isExpanded: true, 
                                      showChevron: false,
                                      isRoot: true,
                                    ),
                                  );
                                }
                                
                                final child = visibleChildren[index - 1];
                                final isHighlighted = _searchQuery.isNotEmpty && 
                                    BlockService.getPlainText(child.content).toLowerCase().contains(_searchQuery.toLowerCase());
                                final bool isDragging = _draggingIndex == index;

                                // Handle Sample (Échantillon) blocks
                                if (child.type == model.BlockType.sample) {
                                  // Get all samples from visible children for gallery mode
                                  final allSamples = visibleChildren
                                      .where((b) => b.type == model.BlockType.sample)
                                      .toList();
                                  
                                  // Get encryption key if the sample is in a sealed folder
                                  String? encryptionKey;
                                  if (child.parentId != null && child.parentId!.isNotEmpty && child.parentId != 'root') {
                                    final parent = _blockService.getBlockSync(child.parentId!);
                                    if (parent != null && parent.folderId != null) {
                                      // Try to get the folder - this would need access to foldersBox
                                      // For now, we'll pass null and let the widget handle it
                                    }
                                  }
                                  
                                  return ReorderableDelayedDragStartListener(
                                    key: ValueKey(child.id),
                                    index: index,
                                    child: SampleItem(
                                      block: child,
                                      isHighlighted: isHighlighted,
                                      allSamples: allSamples,
                                      encryptionKey: encryptionKey,
                                      dragHandle: SizedBox(
                                        width: 48,
                                        height: 48,
                                        child: ReorderableDelayedDragStartListener(
                                          index: index,
                                          child: Center(
                                            child: Padding(
                                              padding: const EdgeInsets.only(right: 12.0),
                                              child: Icon(
                                                Icons.drag_indicator,
                                                size: 18,
                                                color: isDragging ? Colors.green : Colors.grey.shade400,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }

                                if (safeBlock.layoutMode == 'idea_playlist') {
                                  return ReorderableDelayedDragStartListener(
                                    key: ValueKey(child.id),
                                    index: index, 
                                    child: IdeaPlaylistItem(
                                      block: child,
                                      isHighlighted: isHighlighted,
                                    ),
                                  );
                                }

                                return BlockOutlinerItem(
                                  key: ValueKey(child.id),
                                  block: child,
                                  isHighlighted: isHighlighted,
                                  quillController: _getOrCreateController(child),
                                  dragHandle: GreenDotMenu(
                                    block: child,
                                    isRoot: false,
                                  ),
                                  trailing: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: ReorderableDelayedDragStartListener(
                                      index: index,
                                      child: Center(
                                        child: Padding(
                                          padding: const EdgeInsets.only(right: 12.0),
                                          child: Icon(
                                            Icons.drag_indicator,
                                            size: 18,
                                            color: isDragging
                                                ? Colors.green
                                                : Colors.grey.shade400,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SliverToBoxAdapter(child: SizedBox(height: 250)),
                          ],
                        );
                      },
                    ),
                  ),
                  
                  // 2. STICKY INPUT (Floating over the list)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _buildQuickInput(context, safeBlock.id, layoutMode: safeBlock.layoutMode),
                  ),
                ],
              ),
      ),
      // bottomNavigationBar removed to prevent keyboard hiding
    );
  }

  // Copy checklist method
  Future<void> _copyChecklist(BuildContext context, model.Block block) async {
    if (block.checklist == null || block.checklist!.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Aucun item à copier"))
        );
      }
      return;
    }

    final buffer = StringBuffer();
    for (var item in block.checklist!) {
      if (item.isChecked) {
        buffer.writeln('● ${item.text}'); 
      } else {
        buffer.writeln('○ ${item.text}'); 
      }
    }

    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Liste copiée !"))
      );
    }
  }

  Widget _buildQuickInput(BuildContext context, String parentId, {String? layoutMode}) {
    // Watch active controller
    final activeController = context.watch<FocusService>().activeController;
    final isIdeaModule = layoutMode == 'idea_playlist';
    
    return GlobalBottomInputField(
      controller: _quickInputController,
      focusNode: _inputFocusNode,
      hintText: isIdeaModule ? 'Ajouter une idée...' : 'Ajouter une note...',
      onSubmitted: (value) => _submitBlock(parentId),
      onSuffixPressed: () => _submitBlock(parentId),
      topWidget: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildContextualStatusBar(context, activeController),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
            child: _isRecordingMode
              ? AudioRecorderToolbar(
                  key: const ValueKey('recorder'),
                  accentColor: _block?.accentColor != null ? Color(_block!.accentColor!) : null,
                  onFinished: (path) async {
                    setState(() => _isRecordingMode = false);
                    if (path != null) {
                      try {
                        await context.read<BlockService>().createSample(
                          filePaths: [path],
                          mediaType: 'audio',
                          parentId: parentId,
                        );
                        // createSample gère déjà la suppression du fichier temporaire
                        if (mounted) await _loadData();
                      } on FolderLockedException {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('🔒 Dossier verrouillé. Déverrouillez-le d\'abord.')),
                        );
                      } catch (e) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Erreur enregistrement: $e'), backgroundColor: Colors.red),
                        );
                      }
                    }
                  },
                  onCancel: () {
                    setState(() => _isRecordingMode = false);
                  },
                )
              : _showMediaToolbar
                ? KeyedSubtree(key: const ValueKey('media'), child: _buildMediaToolbar(parentId))
                : const SizedBox.shrink(key: ValueKey('empty')),
          ),
        ],
      ),
      prefixWidget: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: _buildMediaAddButton(context, parentId),
      ),
    );
  }

  /// Build the media add button (toggles contextual toolbar)
  Widget _buildMediaAddButton(BuildContext context, String parentId) {
    return IconButton(
      icon: Icon(
        _showMediaToolbar ? LucideIcons.x : LucideIcons.plus, 
        size: 20,
        color: _showMediaToolbar ? Colors.redAccent : Colors.grey,
      ),
      onPressed: () {
        setState(() {
          if (_isRecordingMode) {
            // Cancel recording mode if pressed
            _isRecordingMode = false;
          } else {
            _showMediaToolbar = !_showMediaToolbar;
          }
        });
      },
      tooltip: 'Ajouter un média',
    );
  }

  /// Build the contextual media toolbar (Image & Audio pure buttons)
  Widget _buildMediaToolbar(String parentId) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            offset: const Offset(0, -2),
            blurRadius: 10,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.image, color: Colors.cyan),
            onPressed: () => _pickAndAddImage(context, parentId),
            tooltip: 'Ajouter des images',
          ),
          const SizedBox(width: 16),
          PopupMenuButton<String>(
            icon: const Icon(Icons.mic, color: Colors.purple),
            tooltip: 'Audio',
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            offset: const Offset(0, -110),
            color: Theme.of(context).colorScheme.surface,
            onSelected: (value) {
              if (value == 'import') {
                _pickAndAddAudio(context, parentId);
                setState(() => _showMediaToolbar = false);
              } else if (value == 'record') {
                setState(() {
                  _showMediaToolbar = false;
                  _isRecordingMode = true;
                });
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    Icon(LucideIcons.folder, color: Colors.purple, size: 20),
                    SizedBox(width: 12),
                    Text('Importer un fichier'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'record',
                child: Row(
                  children: [
                    Icon(LucideIcons.mic, color: Colors.redAccent, size: 20),
                    SizedBox(width: 12),
                    Text('Enregistrer un mémo'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndAddImage(BuildContext context, String parentId) async {
    print('--- DEBUT AJOUT IMAGE --- parentId=$parentId');
    try {
      final ImagePicker picker = ImagePicker();
      BiometricService.isInsideSecureZone = true;
      List<XFile> images;
      try {
        images = await picker.pickMultiImage(
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: 85,
        );
      } finally {
        BiometricService.isInsideSecureZone = false;
      }

      print('[IMAGE] Fichiers sélectionnés: ${images.length}');
      for (final img in images) {
        print('[IMAGE] Fichier sélectionné par l\'utilisateur: ${img.path}');
      }
      
      if (images.isNotEmpty && mounted) {
        final filePaths = images.map((img) => img.path).toList();
        print('[IMAGE] Appel createSample avec ${filePaths.length} fichier(s)...');
        
        await context.read<BlockService>().createSample(
          filePaths: filePaths,
          mediaType: 'image',
          parentId: parentId,
        );
        
        print('[IMAGE] createSample terminé — rechargement UI...');
        if (mounted) {
          await _loadData();
          setState(() { _showMediaToolbar = false; });
          print('[IMAGE] UI rechargée. Enfants visibles: ${_visibleChildren.length}');
        }
      } else {
        print('[IMAGE] Aucun fichier sélectionné ou widget démonté.');
      }
    } catch (e, st) {
      print('[IMAGE] ERREUR: $e');
      print('[IMAGE] Stack: $st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur ajout image: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildGlobalToolbarBtn(BuildContext context, QuillController controller, IconData? icon, Attribute attr, {String? label}) {
    // We need to listen to controller changes to update toggle state.
    // Since we are in a ListView in build, this might be tricky.
    // Better: Wrap in AnimatedBuilder listening to controller.
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final style = controller.getSelectionStyle();
        final isToggled = style.attributes.containsKey(attr.key) && 
                          style.attributes[attr.key]!.value == attr.value;
        
        return IconButton(
          icon: icon != null 
            ? Icon(icon, size: 20, color: isToggled ? Theme.of(context).primaryColor : Colors.grey)
            : Text(label ?? '', style: TextStyle(
                fontWeight: FontWeight.bold, 
                color: isToggled ? Theme.of(context).primaryColor : Colors.grey
              )),
          onPressed: () {
            if (isToggled) {
              controller.formatSelection(Attribute.clone(attr, null));
            } else {
              controller.formatSelection(attr);
            }
          },
        );
      },
    );
  }

  Widget _buildContextualStatusBar(BuildContext context, QuillController? activeController) {
    if (_block == null || _block!.layoutMode != 'checklist_focus') {
       if (activeController != null) {
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildGlobalToolbarBtn(context, activeController, LucideIcons.bold, Attribute.bold),
                _buildGlobalToolbarBtn(context, activeController, LucideIcons.italic, Attribute.italic),
                _buildGlobalToolbarBtn(context, activeController, LucideIcons.strikethrough, Attribute.strikeThrough),
                const VerticalDivider(width: 16, indent: 8, endIndent: 8),
                _buildGlobalToolbarBtn(context, activeController, null, Attribute.h1, label: 'H1'),
                _buildGlobalToolbarBtn(context, activeController, null, Attribute.h2, label: 'H2'),
                _buildGlobalToolbarBtn(context, activeController, null, Attribute.blockQuote, label: '""'),
                const VerticalDivider(width: 16, indent: 8, endIndent: 8),
                _buildGlobalToolbarBtn(context, activeController, LucideIcons.list, Attribute.ul),
                _buildGlobalToolbarBtn(context, activeController, LucideIcons.listOrdered, Attribute.ol),
              ],
            ),
          );
       }
       return const SizedBox.shrink();
    }

    // CHECKLIST FOCUS MODE
    final items = _block!.checklist ?? [];
    final total = items.length;
    final completed = items.where((i) => i.isChecked).length;
    final pending = total - completed;
    final accentColor = _block!.accentColor != null ? Color(_block!.accentColor!) : Colors.grey;
    final isShopping = _block!.accentColor == 0xFFFFAB40 || _block!.accentColor == 0xFFFF9800; // Orange
    final isTodo = _block!.accentColor == 0xFF448AFF; // Blue
    
    String statusText = isShopping ? "$pending produit${pending > 1 ? 's' : ''} à acheter" : (isTodo ? "$pending tâche${pending > 1 ? 's' : ''} à faire" : "$pending restants");
    if (total == 0) statusText = isShopping ? "Liste vide" : "Aucune tâche";
    
    IconData statusIcon = isShopping ? LucideIcons.shoppingCart : (isTodo ? LucideIcons.checkSquare : LucideIcons.list);

    return Container(
      margin: const EdgeInsets.only(bottom: 12), // Spacing above input
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: accentColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(statusIcon, size: 16, color: accentColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              statusText,
              style: TextStyle(
                color: accentColor,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          
          // REMOVED: Pinned add item button (replaced by top-add row in V3)

          const SizedBox(width: 8),
          Text(
            "$completed/$total",
            style: TextStyle(
              color: accentColor.withOpacity(0.8),
              fontWeight: FontWeight.w500,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndAddAudio(BuildContext context, String parentId) async {
    print('--- DEBUT AJOUT AUDIO --- parentId=$parentId');
    try {
      BiometricService.isInsideSecureZone = true;
      FilePickerResult? result;
      try {
        result = await FilePicker.platform.pickFiles(
          type: FileType.audio,
          allowMultiple: false,
        );
      } finally {
        BiometricService.isInsideSecureZone = false;
      }

      print('[AUDIO] Résultat picker: ${result != null ? result.files.length : 0} fichier(s)');

      if (result != null && result.files.isNotEmpty && context.mounted) {
        final audioPath = result.files.first.path;
        print('[AUDIO] Fichier sélectionné par l\'utilisateur: $audioPath');
        if (audioPath != null) {
          print('[AUDIO] Appel createSample...');
          await context.read<BlockService>().createSample(
            filePaths: [audioPath],
            mediaType: 'audio',
            parentId: parentId,
          );
          print('[AUDIO] createSample terminé — rechargement UI...');
          if (mounted) {
            await _loadData();
            setState(() { _showMediaToolbar = false; });
            print('[AUDIO] UI rechargée. Enfants visibles: ${_visibleChildren.length}');
          }
        }
      } else {
        print('[AUDIO] Aucun fichier sélectionné ou widget démonté.');
      }
    } catch (e, st) {
      print('[AUDIO] ERREUR: $e');
      print('[AUDIO] Stack: $st');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur ajout audio: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}

