import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // For HapticFeedback
import 'package:provider/provider.dart';
import 'package:external_brain/core/theme/theme_provider.dart';
import '../services/block_service.dart';
import '../models/block_model.dart' as model;
import '../widgets/block_card.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'block_page.dart';
import 'trash_page.dart';
import 'dart:convert'; // For jsonDecode
import '../services/export_service.dart';


class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _quickInputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  
  // Search State
  bool _isSearching = false;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
       context.read<BlockService>().loadRoots();
    });
  }

  @override
  void dispose() {
    _quickInputController.dispose();
    _inputFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // Helper to extract plain text from block content (JSON)
  String _getPlainText(String content) {
    if (content.isEmpty) return '';
    try {
      final List<dynamic> json = jsonDecode(content);
      final buffer = StringBuffer();
      for (var op in json) {
        if (op is Map && op['insert'] is String) {
          buffer.write(op['insert']);
        }
      }
      return buffer.toString().trim();
    } catch (e) {
      return content;
    }
  }

  // Settings Dialog
  Future<bool?> _showDeleteConfirmation(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Supprimer la note ?"),
        content: const Text("Voulez-vous vraiment mettre cette note à la corbeille ?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Annuler"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text("Supprimer"),
          ),
        ],
      ),
    );
  }

  void _showSettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text("Paramètres"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text("Thème sombre"),
                trailing: Consumer<ThemeProvider>(
                  builder: (context, themeProvider, child) {
                    return Switch(
                      value: themeProvider.themeMode == ThemeMode.dark,
                      onChanged: (value) {
                        themeProvider.toggleTheme();
                      },
                    );
                  },
                ),
              ),

             const Divider(),
              
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text("Sauvegarde & Données", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                tileColor: Theme.of(context).primaryColor.withOpacity(0.1), // Highlight Backup
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Theme.of(context).primaryColor, shape: BoxShape.circle),
                  child: const Icon(LucideIcons.downloadCloud, color: Colors.white, size: 20),
                ),
                title: const Text("Créer une sauvegarde", style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text("Sauvegardez tout votre cerveau maintenant"),
                onTap: () async {
                   Navigator.of(context).pop(); 
                   // Immediate feedback
                   if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Préparation de la sauvegarde...")));
                   }
                   final path = await context.read<ExportService>().exportFullSnapshot();
                   if (path == null && context.mounted) {
                     ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Erreur lors de la sauvegarde"), backgroundColor: Colors.red));
                   } else if (context.mounted) {
                       // Success usually handled by Share sheet opening, but we can confirm done.
                   }
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(LucideIcons.uploadCloud, color: Colors.grey),
                title: const Text("Restaurer"),
                subtitle: const Text("Pour récupérer vos données (Danger)"),
                onTap: () async {
                   Navigator.of(context).pop(); 
                   _showRestoreConfirmation(context);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
          actions: <Widget>[
            TextButton(
              child: const Text("Fermer"),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _showRestoreConfirmation(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(children: [Icon(LucideIcons.alertTriangle, color: Colors.red), SizedBox(width: 8), Text("Attention Danger")]),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Vous êtes sur le point de RESTAURER une sauvegarde."),
            SizedBox(height: 8),
            Text("⚠️ TOUTES les données actuelles (notes, idées, tâches) seront EFFACÉES et remplacées par le contenu du fichier.", style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            Text("Voulez-vous créer une sauvegarde préventive avant de continuer ?"),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Annuler"),
          ),
          ElevatedButton(
             onPressed: () async {
               Navigator.pop(context); // Close dialog
               final path = await context.read<ExportService>().exportFullSnapshot();
               
               if (path != null && context.mounted) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Sauvegarde préventive créée. Sélectionnez le fichier à restaurer.")));
                    final success = await context.read<ExportService>().importFullSnapshot(context);
                    if (success && context.mounted) {
                       _showRestoreSuccess(context);
                    }
                  }
               }
             },
             child: const Text("Sauvegarder puis Restaurer"),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
             onPressed: () async {
               Navigator.pop(context); // Close dialog
               final success = await context.read<ExportService>().importFullSnapshot(context);
               if (success && context.mounted) {
                 _showRestoreSuccess(context);
               }
             },
             child: const Text("Restaurer SANS sauvegarde (Risqué)"),
          ),
        ],
      ),
    );
  }

  void _showRestoreSuccess(BuildContext context) {
     showDialog(
       context: context,
       builder: (context) => AlertDialog(
         title: const Text("Restauration Terminée"),
         content: const Text("L'application a été restaurée avec succès."),
         actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text("OK"))],
       ),
     );
  }

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    
    // Trigger load if initialized but empty? 
    // Actually BlockService should just expose a Future or Stream?
    // Current BlockService design: loadRoots() populates rootBlocks list.
    
    if (blockService.initError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 60, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  "Erreur de chargement",
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  blockService.initError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    context.read<BlockService>().retryInit();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text("Réessayer"),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!blockService.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    
    final allBlocks = blockService.rootBlocks;
    
    // FILTER BLOCKS FOR SEARCH
    final filteredBlocks = _searchQuery.isEmpty 
      ? allBlocks 
      : allBlocks.where((b) {
          final content = _getPlainText(b.content).toLowerCase();
          return content.contains(_searchQuery.toLowerCase());
        }).toList();

    final blocks = filteredBlocks;
    final systemBlocks = blocks.where((b) => b.accentColor != null).toList();

    return Scaffold(
      appBar: AppBar(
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
          : null,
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
          : const Text('Cerveau Externe'),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          if (!_isSearching)
            IconButton(
              icon: const Icon(LucideIcons.search),
              onPressed: () {
                setState(() {
                  _isSearching = true;
                });
              },
            ),
            
          // Menu Button (Max 3 items as requested)
          PopupMenuButton<String>(
            icon: const Icon(LucideIcons.menu),
            onSelected: (value) async {
              if (value == 'trash') {
                 // Navigate to Trash Page
                 Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrashPage()));
              } else if (value == 'import') {
                 // Import idea from .whtt file
                 try {
                   final exportService = ExportService(context.read<BlockService>());
                   final newId = await exportService.importIdeaFromWhtt();
                   if (newId != null && context.mounted) {
                     ScaffoldMessenger.of(context).showSnackBar(
                       const SnackBar(content: Text("Idée importée avec succès !"))
                     );
                     // Auto-open imported idea
                     Navigator.of(context).push(
                       MaterialPageRoute(
                         builder: (_) => BlockPage(blockId: newId),
                       ),
                     );
                   }
                 } catch (e) {
                   if (context.mounted) {
                     ScaffoldMessenger.of(context).showSnackBar(
                       SnackBar(content: Text("Erreur d'import: ${e.toString()}"))
                     );
                   }
                 }
              } else if (value == 'settings') {
                 // Settings Dialog
                 _showSettingsDialog(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    Icon(LucideIcons.fileInput, size: 18),
                    SizedBox(width: 8),
                    Text('Importer (.whtt)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'trash',
                child: Row(
                  children: [
                    Icon(LucideIcons.trash2, size: 18),
                    SizedBox(width: 8),
                    Text('Corbeille'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    Icon(LucideIcons.settings, size: 18),
                    SizedBox(width: 8),
                    Text('Paramètres'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),

      body: Column(
        children: [
          // 1. USER NOTES LIST - TOP (INVERTED)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (blocks.where((b) => b.accentColor == null).isNotEmpty)
                   const SizedBox(height: 8), // Just a small spacer instead of text
                Expanded(
                  child: blocks.isEmpty 
                    ? const Center(child: Text("Chargement..."))
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        key: const PageStorageKey('user_notes_list'),
                        itemCount: blocks.where((b) => b.accentColor == null).length,
                        onReorderStart: (index) {
                          HapticFeedback.selectionClick();
                        },
                        onReorderEnd: (index) {
                          HapticFeedback.lightImpact();
                        },
                        proxyDecorator: (child, index, animation) {
                          return AnimatedBuilder(
                            animation: animation,
                            builder: (context, child) {
                              final t = Curves.easeInOut.transform(animation.value);
                              return Transform.scale(
                                scale: 1.0 + (t * 0.05),
                                child: Opacity(
                                  opacity: 0.8,
                                  child: Material(
                                    elevation: 8.0 * t,
                                    borderRadius: BorderRadius.circular(12),
                                    child: child,
                                  ),
                                ),
                              );
                            },
                            child: child,
                          );
                        },
                        onReorder: (oldIndex, newIndex) {
                          final userBlocks = blocks.where((b) => b.accentColor == null).toList();
                          
                          if (oldIndex < userBlocks.length) {
                             final movedBlock = userBlocks[oldIndex];
                             final globalOldIndex = blocks.indexOf(movedBlock);
                             
                             int globalNewIndex;
                             if (newIndex >= userBlocks.length) {
                               globalNewIndex = blocks.length;
                             } else {
                               final targetBlock = userBlocks[newIndex];
                               globalNewIndex = blocks.indexOf(targetBlock);
                             }
                             
                             context.read<BlockService>().reorderChildren('root', globalOldIndex, globalNewIndex);
                          }
                        },
                         itemBuilder: (context, index) {
                           // SHOW: Standard Blocks (No accent) OR Active Ideas (ideaStatus == 1).
                           // Active ideas from the module might have an accent color, but they should appear here.
                           final userBlocks = blocks.where((b) => b.accentColor == null || b.ideaStatus == 1).toList();
                           
                           if (index >= userBlocks.length) return const SizedBox.shrink(key: ValueKey('empty'));
                           
                           final block = userBlocks[index];
                           return Container(
                             key: ValueKey(block.id),
                             margin: const EdgeInsets.only(bottom: 8),
                             child: Row(
                               children: [
                                 // ENHANCED TOUCH TARGET FOR GREEN DOT MENU
                                 SizedBox(
                                   width: 44,
                                   height: 48,
                                   child: Center(
                                     child: PopupMenuButton<String>(
                                       padding: EdgeInsets.zero,
                                       icon: Container(
                                         width: 20,
                                         height: 20,
                                         decoration: BoxDecoration(
                                           color: Colors.green.shade400,
                                           shape: BoxShape.circle,
                                           boxShadow: [
                                             BoxShadow(
                                               color: Colors.green.withOpacity(0.3),
                                               blurRadius: 4,
                                             )
                                           ]
                                         ),
                                       ),
                                       onSelected: (value) async {
                                         if (value == 'delete') {
                                           final confirmed = await _showDeleteConfirmation(context);
                                           if (confirmed == true) {
                                             context.read<BlockService>().moveToTrash(block.id);
                                             if (context.mounted) {
                                               ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Note mise à la corbeille")));
                                             }
                                           }
                                         } else if (value == 'hold') {
                                           await context.read<BlockService>().moveToIdeas(block.id);
                                           if (context.mounted) {
                                             ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Déplacé dans Idées (En attente)")));
                                           }
                                         } else if (value == 'duplicate') {
                                           context.read<BlockService>().deepCopyBlock(block.id, 'root');
                                           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Espace dupliqué !")));
                                         } else if (value == 'export') {
                                           try {
                                             final exportService = ExportService(context.read<BlockService>());
                                             final filePath = await exportService.exportIdeaToWhtt(block.id);
                                             if (filePath != null && context.mounted) {
                                               ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Exporté: ${filePath.split('/').last}")));
                                             } else if (context.mounted) {
                                               ScaffoldMessenger.of(context).showSnackBar(
                                                 const SnackBar(content: Text("Erreur lors de l'export"))
                                               );
                                             }
                                           } catch (e) {
                                             if (context.mounted) {
                                               ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Erreur: ${e.toString()}")));
                                             }
                                           }
                                         }
                                       },
                                        itemBuilder: (context) => [
                                          // NEW: Put on Hold (Only for standard notes, not system modules)
                                          if (block.accentColor == null && (block.parentId == 'root' || block.parentId == 'ideas'))
                                            const PopupMenuItem(
                                              value: 'hold',
                                              child: Row(
                                                children: [
                                                  Icon(LucideIcons.clock, size: 16, color: Colors.orange),
                                                  SizedBox(width: 8),
                                                  Text('Mettre en attente'),
                                                ],
                                              ),
                                            ),
                                          const PopupMenuItem(
                                            value: 'duplicate',
                                            child: Row(
                                              children: [
                                                Icon(LucideIcons.copyPlus, size: 16, color: Colors.blue),
                                                SizedBox(width: 8),
                                                Text('Dupliquer'),
                                              ],
                                            ),
                                          ),
                                          const PopupMenuItem(
                                            value: 'export',
                                           child: Row(
                                             children: [
                                               Icon(LucideIcons.upload, size: 16, color: Colors.green),
                                               SizedBox(width: 8),
                                               Text('Exporter'),
                                             ],
                                           ),
                                         ),
                                         const PopupMenuItem(
                                           value: 'delete',
                                           child: Row(
                                             children: [
                                               Icon(LucideIcons.trash2, size: 16, color: Colors.red),
                                               SizedBox(width: 8),
                                               Text('Supprimer', style: TextStyle(color: Colors.red)),
                                             ],
                                           ),
                                         ),
                                       ],
                                     ),
                                   ),
                                 ),
                                 Expanded(
                                   child: BlockCard(
                                     block: block,
                                     onTap: () {
                                       Navigator.of(context).push(
                                         MaterialPageRoute(
                                           builder: (context) => BlockPage(
                                             blockId: block.id, 
                                             initialBlock: block,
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
               ],
             ),
           ),
           
           // 2. SYSTEM SPACES - BOTTOM (NOW "MODULES")
           Padding(
             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
             child: Text(
               "MODULES",
               style: TextStyle(
                 fontSize: 11, 
                 letterSpacing: 1.2,
                 fontWeight: FontWeight.w800, 
                 color: Theme.of(context).colorScheme.outline.withOpacity(0.7)
               ),
             ),
           ),
           
           SizedBox(
             height: 90,
             child: systemBlocks.isEmpty
               ? const Center(child: Text("Chargement..."))
               : ListView.builder(
                   scrollDirection: Axis.horizontal,
                   padding: const EdgeInsets.symmetric(horizontal: 12),
                   itemCount: systemBlocks.length,
                   itemBuilder: (context, index) {
                     final block = systemBlocks[index];
                     final accentColor = block.accentColor != null ? Color(block.accentColor!) : Colors.grey;
                     
                     // Calc progress
                     final total = block.checklist?.length ?? 0;
                     final done = block.checklist?.where((x) => x.isChecked).length ?? 0;

                     return Container(
                       width: 190,
                       margin: const EdgeInsets.only(right: 12, bottom: 8),
                       decoration: BoxDecoration(
                         color: Theme.of(context).cardColor,
                         borderRadius: BorderRadius.circular(16),
                         border: Border.all(
                           color: Theme.of(context).dividerColor.withOpacity(0.4),
                         ),
                         boxShadow: [
                           BoxShadow(
                             color: Colors.black.withOpacity(0.04),
                             blurRadius: 10,
                             offset: const Offset(0, 4),
                           )
                         ],
                       ),
                       child: Material(
                         color: Colors.transparent,
                         child: InkWell(
                           onTap: () => _navigateToBlock(context, block),
                           borderRadius: BorderRadius.circular(16),
                           child: Padding(
                             padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                             child: Row(
                               children: [
                                 // STATIC GREEN DOT
                                 Container(
                                   width: 8,
                                   height: 8,
                                   decoration: BoxDecoration(
                                     color: Colors.green.shade400,
                                     shape: BoxShape.circle,
                                   ),
                                 ),
                                 const SizedBox(width: 12),
                                 
                                 // ICON & TEXT CONTENT
                                 Expanded(
                                   child: Column(
                                     crossAxisAlignment: CrossAxisAlignment.start,
                                     mainAxisAlignment: MainAxisAlignment.center,
                                     children: [
                                       Row(
                                         children: [
                                           Icon(
                                             _getIconForBlock(block),
                                             size: 16,
                                             color: accentColor,
                                           ),
                                           const SizedBox(width: 8),
                                           Expanded(
                                             child: Text(
                                               _getPlainText(block.content),
                                               style: const TextStyle(
                                                 fontSize: 14, 
                                                 fontWeight: FontWeight.w700
                                               ),
                                               maxLines: 1,
                                               overflow: TextOverflow.ellipsis,
                                             ),
                                           ),
                                         ],
                                       ),
                                       const SizedBox(height: 4),
                                        Text(
                                          _getModuleCountText(context, block),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Theme.of(context).colorScheme.outline,
                                            fontWeight: FontWeight.w500
                                          ),
                                        ),
                                     ],
                                   ),
                                 ),
                               ],
                             ),
                           ),
                         ),
                       ),
                     );
                   },
                 ),
           ),
          
          _buildQuickInput(context),
        ],
      ),
    );
  }

  String _getModuleCountText(BuildContext context, model.Block block) {
    // 1. Checklists
    if (block.checklist != null && block.checklist!.isNotEmpty) {
      final total = block.checklist!.length;
      final done = block.checklist!.where((x) => x.isChecked).length;
      return "$done/$total terminé(s)";
    }

    // 2. Count Children (Exact count)
    final count = block.childrenIds.length;
    
    // 3. Determine Label
    String label = "note";
    if (block.layoutMode == 'idea_playlist') {
       label = "idée";
    } else if (block.layoutMode == 'debt_list') {
       label = "dette"; // "1 dette" means 1 person in the list? No, FinanceItemTile is a Person. So "1 personne" or "1 dossier"?
       // User asked: "si cest dettes 1 dette". So let's use "dette" or "dossier".
       // Actually a "debt_list" contains "Person" blocks. 
       // If I have 1 person, I have "1 dette" (in the sense of 1 debt relationship).
       // User said: "pareil pour creancier et dette".
       // Let's stick to user request: "1 dette", "1 créancier".
       label = "dette";
    } else if (block.layoutMode == 'creditor_list') {
       label = "créancier";
    } else if (block.content.toLowerCase().contains("rdv")) {
       label = "rdv";
    }
    
    // 4. Formatting
    if (count == 0) return "0 $label"; // Or "Vide"? User said "quand il ya 0 ca m'affiche 1". They want 0 to be displayed as 0 (or correct count).
    
    // Pluralize
    if (count > 1) label += "s";
    
    return "$count $label";
  }

  IconData _getIconForBlock(model.Block block) {
    if (block.accentColor == 0xFFFFAB40) return LucideIcons.shoppingCart;
    if (block.accentColor == 0xFF448AFF) return LucideIcons.checkSquare;
    if (block.accentColor == 0xFFE040FB) return LucideIcons.calendar;
    if (block.accentColor == 0xFFFFC107) return LucideIcons.lightbulb;
    return LucideIcons.box;
  }

  void _navigateToBlock(BuildContext context, model.Block block) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => BlockPage(
          blockId: block.id,
          initialBlock: block,
        ),
      ),
    );
  }

  Widget _buildSpaceTile(BuildContext context, model.Block block) {
     final themeProvider = context.watch<ThemeProvider>();
     final isGamerMode = themeProvider.isGamerMode;
     final isDark = Theme.of(context).brightness == Brightness.dark;

     final accentColor = block.accentColor != null ? Color(block.accentColor!) : Colors.blueGrey;
     
     // Extract title
     String title = "Espace";
     try {
       final List<dynamic> json = jsonDecode(block.content);
       for (var op in json) {
         if (op['insert'] is String) {
           title = op['insert'].toString().trim();
           break;
         }
       }
     } catch (_) {}

     IconData icon = LucideIcons.box;
     if (block.accentColor == 0xFFFFAB40) icon = LucideIcons.shoppingCart;
     else if (block.accentColor == 0xFF448AFF) icon = LucideIcons.checkSquare;
     else if (block.accentColor == 0xFFE040FB) icon = LucideIcons.calendar;
     else if (block.accentColor == 0xFFFFC107) icon = LucideIcons.lightbulb;
     
     // Progress logic
     int count = 0;
     int total = 0;
     if (block.checklist != null && block.checklist!.isNotEmpty) {
        total = block.checklist!.length;
        count = block.checklist!.where((i) => i.isChecked).length;
     } else {
        total = block.childrenIds.length;
     }

     // STYLES
     final Color bgColor;
     final BoxBorder? border;
     final List<BoxShadow>? shadows;
     final Color iconColor;
     final Color badgeColor;

     if (isGamerMode) {
        // GAMER X (Neon)
        bgColor = isDark ? Colors.grey.shade900 : Colors.white;
        border = Border.all(color: accentColor.withOpacity(isDark ? 0.3 : 0.2), width: 1.5);
        shadows = [BoxShadow(color: accentColor.withOpacity(0.1), blurRadius: 12, offset: const Offset(0, 4))];
        iconColor = accentColor;
        badgeColor = accentColor;
     } else {
        // DEFAULT (Sober) - Clean & Elegant
        bgColor = isDark ? Colors.grey.shade900 : Colors.white;
        border = Border.all(
          color: isDark ? Colors.grey.shade700 : Colors.grey.shade200, 
          width: 1
        );
        shadows = isDark ? [] : [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          )
        ];
        iconColor = accentColor.withOpacity(0.7); // Use accent but muted
        badgeColor = accentColor.withOpacity(0.8);
     }
     
     // New "Dock Item" Design with Badge
     return Column(
       mainAxisSize: MainAxisSize.min,
       children: [
         Hero(
           tag: block.id,
           child: Material(
             color: Colors.transparent,
             child: InkWell(
               onTap: () => _navigateToBlock(context, block),
               borderRadius: BorderRadius.circular(24),
               child: Stack(
                 alignment: Alignment.topRight,
                 clipBehavior: Clip.none,
                 children: [
                   Container(
                     width: 64, 
                     height: 64,
                     decoration: BoxDecoration(
                       color: bgColor,
                       borderRadius: BorderRadius.circular(24),
                       border: border,
                       boxShadow: shadows,
                     ),
                     alignment: Alignment.center,
                     child: Icon(icon, size: 28, color: iconColor),
                   ),
                   // Count Badge
                   if (total > 0)
                     Positioned(
                       top: -4,
                       right: -4,
                       child: Container(
                         padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                         decoration: BoxDecoration(
                           color: badgeColor,
                           borderRadius: BorderRadius.circular(10),
                           border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2),
                         ),
                         child: Text(
                           block.checklist != null ? "$count/$total" : "$total",
                           style: const TextStyle(
                             fontSize: 10,
                             fontWeight: FontWeight.bold,
                             color: Colors.white,
                           ),
                         ),
                       ),
                     ),
                 ],
               ),
             ),
           ),
         ),
         const SizedBox(height: 8),
         SizedBox(
           width: 80,
           child: Text(
             title,
             textAlign: TextAlign.center,
             style: TextStyle(
               fontSize: 12,
               fontWeight: FontWeight.w600,
               color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
             ),
             maxLines: 1,
             overflow: TextOverflow.ellipsis,
           ),
         ),
       ],
     );
  }

  Widget _buildQuickInput(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _quickInputController,
                focusNode: _inputFocusNode,
                decoration: InputDecoration(
                  hintText: 'Écrire une pensée...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                onSubmitted: (value) => _submitBlock(),
              ),
            ),
            const SizedBox(width: 8),
            FloatingActionButton.small(
              onPressed: _submitBlock,
              elevation: 0,
              child: const Icon(LucideIcons.arrowUp),
            ),
          ],
        ),
      ),
    );
  }

  void _submitBlock() async {
    final text = _quickInputController.text.trim();
    if (text.isNotEmpty) {
      final newBlockId = await context.read<BlockService>().createBlock(text);
      _quickInputController.clear();
      _inputFocusNode.requestFocus();
      
      // Auto-navigate to checklist spaces
      if (newBlockId != null && mounted) {
        final newBlock = await context.read<BlockService>().getBlock(newBlockId);
        if (newBlock != null && newBlock.layoutMode == 'checklist_focus') {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => BlockPage(
                blockId: newBlockId,
                initialBlock: newBlock,
              ),
            ),
          );
        }
      }
    }
  }
}
