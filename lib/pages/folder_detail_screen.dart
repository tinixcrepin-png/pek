import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/idea_folder_model.dart';
import '../models/block_model.dart' as model;
import '../services/block_service.dart';
import '../services/focus_service.dart';
import '../widgets/block_card.dart';
import '../widgets/green_dot_menu.dart';
import '../widgets/folder_list_item.dart';
import '../widgets/global_bottom_input_field.dart';
import '../widgets/pensee_options_menu.dart';
import 'block_page.dart';
import '../widgets/secure_folder_settings_sheet.dart';

class FolderDetailScreen extends StatefulWidget {
  final IdeaFolder folder;
  final String parentBlockId; // usually 'root'
  final bool showGraceDialog;

  const FolderDetailScreen({
    super.key,
    required this.folder,
    required this.parentBlockId,
    this.showGraceDialog = false,
  });

  @override
  State<FolderDetailScreen> createState() => _FolderDetailScreenState();
}

class _FolderDetailScreenState extends State<FolderDetailScreen> {
  final TextEditingController _quickInputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  
  // Search State
  bool _isSearching = false;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.showGraceDialog) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showGraceNoticeDialog());
    }
  }

  void _showGraceNoticeDialog() {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: const [
          Icon(LucideIcons.shieldAlert, color: Colors.orangeAccent, size: 22),
          SizedBox(width: 10),
          Expanded(child: Text("Coffre en cours de scellement",
            style: TextStyle(color: Colors.orangeAccent, fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        content: const Text(
          "Le dossier n'est pas encore totalement scellé. La validation finale de votre secret aura lieu dans 24h. Vous pouvez forcer cette validation dans les paramètres.",
          style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx),
            child: const Text("J'ai compris"),
          ),
        ],
      ),
    );
  }

  void _submitBlock() async {
    final text = _quickInputController.text.trim();
    if (text.isEmpty) return;

    // Create a new Pensee inside this folder
    final content = '[{"insert":"$text\\n"}]';
    final blockService = context.read<BlockService>();
    final newBlock = model.Block.create(
      content: content,
      type: model.BlockType.note,
      parentId: 'root', // Pensées are always at root parentId
    ).copyWith(folderId: widget.folder.id);

    await blockService.box.put(newBlock.id, newBlock);

    // Also append to root blocks list manually to ensure it shows up there (rootBlocks is a computed property though)
    final rootBlock = blockService.box.get('root');
    if (rootBlock != null) {
      final updatedChildren = List<String>.from(rootBlock.childrenIds)..add(newBlock.id);
      await blockService.box.put('root', rootBlock.copyWith(childrenIds: updatedChildren));
    }
    
    setState(() {
      _quickInputController.clear();
      _inputFocusNode.requestFocus();
    });
  }

  void _showAddExistingDialog() {
    final blockService = context.read<BlockService>();
    // Get all root Pensées that are not yet in any folder
    final availablePensees = blockService.rootBlocks.where((b) => 
        !b.isDeleted && 
        b.accentColor == null && 
        b.folderId == null
    ).toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF151515), // Dark background
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        String searchQuery = "";
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filteredPensees = availablePensees.where((p) {
              if (searchQuery.isEmpty) return true;
              return p.content.toLowerCase().contains(searchQuery.toLowerCase());
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                top: 24,
                left: 16,
                right: 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                   const Text("Ajouter à ce dossier", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                   const SizedBox(height: 16),
                   TextField(
                     autofocus: true,
                     style: const TextStyle(color: Colors.white),
                     decoration: InputDecoration(
                       hintText: "Rechercher une pensée...",
                       hintStyle: const TextStyle(color: Colors.white54),
                       prefixIcon: const Icon(LucideIcons.search, color: Colors.white54),
                       filled: true,
                       fillColor: Colors.white.withOpacity(0.05),
                       border: OutlineInputBorder(
                         borderRadius: BorderRadius.circular(12),
                         borderSide: BorderSide.none,
                       ),
                     ),
                     onChanged: (val) {
                       setModalState(() {
                         searchQuery = val;
                       });
                     },
                   ),
                   const SizedBox(height: 16),
                   if (filteredPensees.isEmpty)
                     const Padding(
                       padding: EdgeInsets.all(32),
                       child: Center(child: Text("Aucune pensée trouvée.", style: TextStyle(color: Colors.white54))),
                     )
                   else
                     Flexible(
                       child: ListView.builder(
                         shrinkWrap: true,
                         itemCount: filteredPensees.length,
                         itemBuilder: (context, index) {
                           final pensee = filteredPensees[index];
                           
                           // Extract text and replace newlines
                           String text = pensee.content;
                           if (text.contains('"insert":"')) {
                              final buffer = StringBuffer();
                              try {
                                 final List<dynamic> json = jsonDecode(text);
                                 for (final op in json) {
                                   if (op['insert'] is String) buffer.write(op['insert']);
                                 }
                                 text = buffer.toString();
                              } catch (_) {}
                           }
                           text = text.replaceAll('\n', ' ').trim();
                           if (text.isEmpty) text = 'Sans titre';

                           return Container(
                             margin: const EdgeInsets.only(bottom: 8),
                             decoration: BoxDecoration(
                               color: const Color(0xFF1E1E1E),
                               borderRadius: BorderRadius.circular(16),
                               border: Border.all(color: Colors.white.withOpacity(0.05)),
                             ),
                             child: Material(
                               color: Colors.transparent,
                               child: InkWell(
                                 borderRadius: BorderRadius.circular(16),
                                 onTap: () {
                                   context.read<BlockService>().updateBlock(pensee.copyWith(folderId: widget.folder.id));
                                   Navigator.pop(ctx);
                                   ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pensée ajoutée à ${widget.folder.name}')));
                                 },
                                 child: Padding(
                                   padding: const EdgeInsets.all(16),
                                   child: Row(
                                     children: [
                                       Container(
                                         width: 8,
                                         height: 8,
                                         decoration: const BoxDecoration(
                                           color: Colors.greenAccent,
                                           shape: BoxShape.circle,
                                         ),
                                       ),
                                       const SizedBox(width: 16),
                                       Expanded(
                                         child: Text(
                                           text,
                                           style: const TextStyle(color: Colors.white, fontSize: 15),
                                           maxLines: 1,
                                           overflow: TextOverflow.ellipsis,
                                         ),
                                       ),
                                       const Icon(LucideIcons.chevronRight, color: Colors.white24, size: 18),
                                     ],
                                   ),
                                 ),
                               ),
                             ),
                           );
                         },
                       ),
                     ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showCreateSubFolderDialog(BuildContext context) {
    String newFolderName = "";
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Nouveau Sous-Dossier"),
          content: TextField(
            autofocus: true,
            decoration: const InputDecoration(labelText: "Nom du dossier"),
            onChanged: (val) => newFolderName = val,
            onSubmitted: (_) {
               if (newFolderName.trim().isNotEmpty) {
                 context.read<BlockService>().createIdeaFolder(newFolderName.trim(), parentFolderId: widget.folder.id);
                 Navigator.pop(context);
               }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Annuler"),
            ),
            ElevatedButton(
              onPressed: () {
                if (newFolderName.trim().isNotEmpty) {
                  context.read<BlockService>().createIdeaFolder(newFolderName.trim(), parentFolderId: widget.folder.id);
                  Navigator.pop(context);
                }
              },
              child: const Text("Créer"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<BlockService>(); 
    final blockService = context.read<BlockService>();
    
    final allPensees = blockService.rootBlocks
        .where((b) => !b.isDeleted && b.accentColor == null && b.folderId == widget.folder.id)
        .toList();

    List<dynamic> pensees;
    if (_searchQuery.isEmpty) {
        pensees = allPensees;
    } else {
        pensees = blockService.searchOmni(_searchQuery, allPensees);
    }

    // LIFO Sort for pinned items within the folder (Only if not searching, omni-search handles its own order)
    if (_searchQuery.isEmpty) {
      pensees.sort((a, b) {
        final blockA = a as model.Block;
        final blockB = b as model.Block;
        if (blockA.pinnedAt != null && blockB.pinnedAt != null) {
          return blockB.pinnedAt!.compareTo(blockA.pinnedAt!);
        } else if (blockA.pinnedAt != null) {
          return -1;
        } else if (blockB.pinnedAt != null) {
          return 1;
        } else {
          return 0; // Maintain natural ordering for rest
        }
      });
    }

    final allSubFolders = blockService.getIdeaFolders()
        .where((f) => f.parentFolderId == widget.folder.id)
        .toList();
        
    final subFolders = _searchQuery.isEmpty 
        ? allSubFolders 
        : allSubFolders.where((f) => f.name.toLowerCase().contains(_searchQuery.toLowerCase())).toList();

    // Always sort subFolders if they exist
    subFolders.sort((a, b) {
      if (a.pinnedAt != null && b.pinnedAt != null) {
        return b.pinnedAt!.compareTo(a.pinnedAt!);
      } else if (a.pinnedAt != null) return -1;
      else if (b.pinnedAt != null) return 1;
      else return b.createdAt.compareTo(a.createdAt);
    });

    final List<dynamic> children = [...subFolders, ...pensees];
    final int ideaCount = allPensees.length; // Use total count for title

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: _isSearching
          ? IconButton(
              icon: const Icon(LucideIcons.arrowLeft),
              onPressed: () {
                setState(() {
                  _isSearching = false;
                  _searchQuery = "";
                  _searchController.clear();
                });
              },
            )
          : IconButton(
              icon: const Icon(LucideIcons.arrowLeft),
              onPressed: () => Navigator.of(context).pop(),
            ),
        centerTitle: false,
        title: _isSearching
          ? TextField(
              controller: _searchController,
              autofocus: true,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(
                hintText: "Rechercher...",
                border: InputBorder.none,
                hintStyle: TextStyle(color: Colors.grey),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                 Text(
                   widget.folder.name,
                   style: const TextStyle(fontSize: 20, fontWeight: FontWeight.normal),
                 ),
                 Text(
                   "${ideaCount} élément${ideaCount > 1 ? 's' : ''}",
                   style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                 ),
              ],
            ),
        actions: [
          if (!_isSearching) ...[
            IconButton(
              icon: const Icon(LucideIcons.search),
              tooltip: "Rechercher",
              onPressed: () {
                setState(() {
                  _isSearching = true;
                });
              },
            ),
            IconButton(
              icon: const Icon(LucideIcons.listPlus),
              tooltip: "Ajouter existant",
              onPressed: _showAddExistingDialog,
            ),
            IconButton(
              icon: const Icon(LucideIcons.folderPlus),
              color: Colors.amberAccent,
              tooltip: "Nouveau Dossier",
              onPressed: () => _showCreateSubFolderDialog(context),
            ),
            if (widget.folder.isSecure)
              IconButton(
                icon: const Icon(LucideIcons.settings),
                tooltip: "Paramètres du Coffre",
                color: Colors.white54,
                onPressed: () {
                  SecureFolderSettingsSheet.show(context, widget.folder);
                },
              ),
          ],
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Column(
          children: [
            Expanded(
              child: children.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(LucideIcons.folderOpen, size: 60, color: Colors.white.withOpacity(0.1)),
                          const SizedBox(height: 16),
                          Text("Ce dossier est vide", style: TextStyle(color: Colors.white.withOpacity(0.4))),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 20, top: 8),
                      itemCount: children.length,
                      itemBuilder: (context, index) {
                         final item = children[index];
                         
                         if (item is IdeaFolder) {
                             final count = blockService.rootBlocks.where((b) => b.folderId == item.id && !b.isDeleted).length;
                             return Container(
                                 key: ValueKey('folder_${item.id}'),
                                 margin: const EdgeInsets.only(bottom: 8),
                                 child: FolderListItem(
                                   folder: item as IdeaFolder,
                                   ideaCount: count,
                                   onTap: () {
                                      Navigator.of(context).push(MaterialPageRoute(
                                        builder: (_) => FolderDetailScreen(
                                          folder: item,
                                          parentBlockId: 'root',
                                        ),
                                      ));
                                   },
                                 ),
                             );
                         }

                         // IF PENSÉE
                         model.Block block;
                         String? snippet;
                         
                         if (item is Map<String, dynamic>) {
                            block = item['block'] as model.Block;
                            snippet = item['snippet'] as String?;
                         } else {
                            block = item as model.Block;
                         }
                         
                         return Container(
                           key: ValueKey('block_${block.id}'),
                           margin: const EdgeInsets.only(bottom: 8),
                           child: Row(
                             children: [
                               SizedBox(
                                 width: 44,
                                 height: 48,
                                 child: Center(
                                   child: PenseeGreenDotMenu(block: block),
                                 ),
                               ),
                               Expanded(
                                 child: BlockCard(
                                   block: block,
                                   searchSnippet: snippet,
                                   searchQuery: _searchQuery.isEmpty ? null : _searchQuery,
                                   onTap: () {
                                     Navigator.of(context).push(
                                       MaterialPageRoute(
                                         builder: (context) => BlockPage(
                                           blockId: block.id, 
                                           initialBlock: block,
                                           initialSearchQuery: _searchQuery.isNotEmpty ? _searchQuery : null,
                                         ),
                                       ),
                                     );
                                   },
                                 ),
                               ),
                             ],
                           ),
                         );
                      },
                    ),
            ),
            GlobalBottomInputField(
              controller: _quickInputController,
              focusNode: _inputFocusNode,
              hintText: 'Ajouter une pensée dans ce dossier...',
              onSubmitted: (_) => _submitBlock(),
              onSuffixPressed: _submitBlock,
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _quickInputController.dispose();
    _inputFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }
}
