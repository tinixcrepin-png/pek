
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:uuid/uuid.dart';
import '../models/block_model.dart' as model;
import 'package:flutter/services.dart'; // For Clipboard
import '../services/block_service.dart';
import '../services/focus_service.dart';
import '../widgets/block_card.dart';
import '../widgets/block_editor.dart';
import '../widgets/block_outliner_item.dart';
import '../widgets/block_content_widget.dart';
import '../widgets/idea_playlist_item.dart';
import '../widgets/idea_stats_header.dart';
import '../widgets/creditors_module.dart';
import '../widgets/debts_module.dart';
import '../widgets/appointment_tile.dart';
import '../widgets/add_appointment_dialog.dart';

class BlockPage extends StatefulWidget {
  final String blockId;
  final model.Block? initialBlock;

  const BlockPage({super.key, required this.blockId, this.initialBlock});

  @override
  State<BlockPage> createState() => _BlockPageState();
}

class _BlockPageState extends State<BlockPage> {
  final TextEditingController _quickInputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  model.BlockType _selectedQuickType = model.BlockType.note;
  
  // State for data
  model.Block? _block;
  List<model.Block>? _children;
  bool _isLoading = true;
  bool _hasInitialFocus = false; // Guard to prevent focus fighting on rebuilds

  @override
  void initState() {
    super.initState();
    _block = widget.initialBlock;
    // Load initial data
    _loadData();
    // Listen for updates
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BlockService>().addListener(_onDataChanged);
    });
  }

  // Search State
  bool _isSearching = false;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    context.read<BlockService>().removeListener(_onDataChanged);
    _quickInputController.dispose();
    _inputFocusNode.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onDataChanged() {
    _loadData();
  }

  Future<void> _loadData() async {
    final blockService = context.read<BlockService>();
    try {
      final results = await Future.wait([
        blockService.getBlock(widget.blockId),
        blockService.getChildren(widget.blockId),
      ]);
      
      if (mounted) {
        setState(() {
          _block = results[0] as model.Block?;
          _children = results[1] as List<model.Block>;
          _isLoading = false;
        });
        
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
              padding: const EdgeInsets.all(16),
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
                    final parentTitle = _getPlainText(snapshot.data!.content);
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
                _getPlainText(safeBlock.content),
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
        child: Column(
          children: [
            // IDEA STATS HEADER (Only in Idea Playlist Mode)
            if (safeBlock.layoutMode == 'idea_playlist')
              IdeaStatsHeader(
                waitingCount: children.where((b) => !b.isDeleted && b.ideaStatus == 0).length,
                activeCount: children.where((b) => !b.isDeleted && b.ideaStatus == 1).length,
                doneCount: children.where((b) => !b.isDeleted && b.ideaStatus == 3).length,
              ),

            Expanded(
              child: ReorderableListView.builder(
                scrollController: _scrollController,
                padding: const EdgeInsets.only(bottom: 20),
                itemCount: children.where((b) => !b.isDeleted).length + 1, // +1 for Root Block
                onReorder: (oldIndex, newIndex) {
                  if (oldIndex == 0 || newIndex == 0) return;
                  final childOldIndex = oldIndex - 1;
                  final childNewIndex = newIndex - 1;
                  
                  // We must use the filtered list to find the actual ID being moved?
                  // ReorderableListView works on indices. If we hide items, indices mismatch.
                  // CRITICAL: filtering in UI but not in logic will cause issues.
                  // Better to filter the LIST `children` itself inside the build method source.
                  context.read<BlockService>().reorderChildren(safeBlock.id, childOldIndex, childNewIndex);
                },
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Container(
                      key: const ValueKey('root_block'),
                      child: Material(
                        type: MaterialType.transparency,
                        child: BlockContentWidget(
                          block: safeBlock,
                          isExpanded: true, 
                          showChevron: false,
                          isRoot: true,
                        ),
                      ),
                    );
                  }
                  
                  final child = children[index - 1];
                  
                  final isHighlighted = _searchQuery.isNotEmpty && 
                                        _getPlainText(child.content).toLowerCase().contains(_searchQuery.toLowerCase());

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

                  return ReorderableDelayedDragStartListener(
                    key: ValueKey(child.id),
                    index: index, 
                    child: BlockOutlinerItem(
                      block: child,
                      isHighlighted: isHighlighted,
                    ),
                  );
                },
              ),
            ),
            // INPUT AS PART OF COLUMN (Moves with Keyboard)
            _buildQuickInput(context, safeBlock.id, layoutMode: safeBlock.layoutMode),
          ],
        ),
      ),
      // bottomNavigationBar removed to prevent keyboard hiding
    );
  }

  Future<void> _copyAllContent(BuildContext context, model.Block root, List<model.Block> children) async {
    final buffer = StringBuffer();
    buffer.writeln("# ${_getPlainText(root.content)}\n");
    
    // 1. Copy Checklist Items (if any)
    if (root.checklist != null && root.checklist!.isNotEmpty) {
      for (var item in root.checklist!) {
        buffer.writeln((item.isChecked ? "[x] " : "[ ] ") + item.text);
      }
      buffer.writeln(); // Spacing
    }

    // 2. Copy Children Blocks
    for (var child in children) {
      final text = _getPlainText(child.content);
      if (child.type == model.BlockType.task) {
        buffer.writeln((child.isCompleted ? "[x] " : "[ ] ") + text);
      } else if (child.type == model.BlockType.heading) {
        buffer.writeln("## $text");
      } else {
        buffer.writeln(text);
      }
    }
    
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if(context.mounted) {
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Contenu copié !")));
    }
  }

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
    
    return Container(
      padding: const EdgeInsets.only(bottom: 16, left: 16, right: 16, top: 8), 
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            offset: const Offset(0, -4),
            blurRadius: 10,
          ),
        ],
      ),
      child: SafeArea( // Ensures it respects bottom notch/safe area
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // (Toolbar logic moved to _buildContextualStatusBar)

            _buildContextualStatusBar(context, activeController),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quickInputController,
                    focusNode: _inputFocusNode,
                    decoration: InputDecoration(
                      hintText: isIdeaModule ? 'Ajouter une idée...' : 'Ajouter une note...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    ),
                    onSubmitted: (value) => _submitBlock(parentId),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: () => _submitBlock(parentId),
                  icon: const Icon(LucideIcons.arrowUp), 
                  style: IconButton.styleFrom(
                     backgroundColor: Theme.of(context).primaryColor,
                     foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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



  String _getPlainText(String content) {
    if (content.isEmpty) return 'Sans titre';
    try {
      final List<dynamic> json = jsonDecode(content); // Need import 'dart:convert'
      final buffer = StringBuffer();
      for (var op in json) {
        if (op['insert'] is String) {
          buffer.write(op['insert']);
        }
      }
      final text = buffer.toString().trim();
      return text.isEmpty ? 'Sans titre' : text;
    } catch (e) {
      return content;
    }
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
          
          // PINNED ADD ITEM BUTTON
          TextButton.icon(
            onPressed: () {
              context.read<BlockService>().addChecklistItem(_block!.id, '');
            },
            icon: Icon(LucideIcons.plusCircle, size: 14, color: accentColor),
            label: Text(
              "Ajouter un item",
              style: TextStyle(
                color: accentColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),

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

  void _scrollToFirstMatch(String query, List<model.Block> children) {
    if (query.isEmpty) return;
    
    final q = query.toLowerCase();
    int matchIndex = -1;
    
    for (int i = 0; i < children.length; i++) {
      if (_getPlainText(children[i].content).toLowerCase().contains(q)) {
        matchIndex = i;
        break;
      }
    }
    
    if (matchIndex != -1 && _scrollController.hasClients) {
      // Very rough estimation: items are roughly 60-100px.
      // Root block (index 0) is roughly 60px.
      final offset = 60.0 + (matchIndex * 80.0);
      _scrollController.animateTo(
        offset.clamp(0.0, _scrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }
}


