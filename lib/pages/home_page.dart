import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // For HapticFeedback
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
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
import '../services/biometric_service.dart';
import '../widgets/add_appointment_dialog.dart';
import '../services/export_service.dart';
import '../widgets/global_bottom_input_field.dart';
import '../widgets/showcase/neural_hub.dart';
import 'auth_screen.dart';
import '../widgets/folder_list_item.dart';
import 'folder_detail_screen.dart';
import '../widgets/pensee_options_menu.dart';
import '../models/idea_folder_model.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final TextEditingController _quickInputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  
  // Resume Lock State
  DateTime? _pausedAt;
  bool _isShowingAuthOverlay = false;
  bool _isAuthenticating = false; // 🔒 Anti-loop lock
  
  
  // Search State
  bool _isSearching = false;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
       context.read<BlockService>().loadRoots();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _quickInputController.dispose();
    _inputFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    super.didChangeAppLifecycleState(state);

    // ── Fix 1: Only react to PAUSED (real background), ignore INACTIVE ────
    // inactive = notification shade, screenshot, volume HUD — do NOT lock.
    if (state == AppLifecycleState.paused) {
      // If an internal auth dialog is open (vault/settings), don't record pause.
      // The system briefly pauses the app while the biometric prompt is shown.
      if (!BiometricService.isInternalAuthProcess) {
        _pausedAt = DateTime.now();
      }
      return;
    }

    if (state != AppLifecycleState.resumed) return;

    // ── Fix 2: Internal auth guard ────────────────────────────────────────
    // If ANY local_auth dialog is open (vault, settings, folder delete), skip.
    if (_isAuthenticating || _isShowingAuthOverlay || BiometricService.isInternalAuthProcess) {
      return;
    }

    // ── Fix 3: 10-second grace period ────────────────────────────────────
    if (_pausedAt == null) return;
    final elapsed = DateTime.now().difference(_pausedAt!);
    _pausedAt = null; // Reset it here to prevent stale lock on soft transitions (inactive->resumed)
    
    if (elapsed < const Duration(seconds: 10)) return;

    // ── Fix 4: Ignore app lock if user is inside a Secure Zone (BlockPage, Gallery)
    if (BiometricService.isInsideSecureZone) return;

    final isEnabled = await BiometricService().isBiometricEnabled();
    if (isEnabled && mounted) {
      _showAuthOverlay();
    }
  }

  void _showAuthOverlay() async {
    if (_isShowingAuthOverlay || _isAuthenticating || !mounted) return;
    
    try {
      _isAuthenticating = true; // 🔒 Lock BEFORE showing overlay
      setState(() => _isShowingAuthOverlay = true);
      
      await Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => AuthScreen(isResumeCheck: true),
        ),
      );
      
      if (mounted) {
        setState(() => _isShowingAuthOverlay = false);
      }
    } finally {
      // Unlock + clear pause timestamp so any deferred `resumed` event
      // that fires after the overlay is dismissed won't re-trigger auth.
      await Future.delayed(const Duration(milliseconds: 500));
      _isAuthenticating = false;
      if (mounted) setState(() { _pausedAt = null; });
    }
  }

  Widget _buildDragListener({required Key key, required int index, required Widget child}) {
    bool useDelay = true;
    if (!kIsWeb) {
      if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
        useDelay = false;
      }
    }
    if (useDelay) {
      return ReorderableDelayedDragStartListener(key: key, index: index, child: child);
    } else {
      return ReorderableDragStartListener(key: key, index: index, child: child);
    }
  }

  // Helper to extract plain text from block content (JSON)
  // _getPlainText removed in favor of BlockService.getPlainText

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
              
              // Biometric Security Section
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text("Sécurité", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                ),
              ),
              _BiometricToggle(),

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
            enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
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

  void _showMoveToFolderDialog(BuildContext context, model.Block block) {
       final folders = context.read<BlockService>().getIdeaFolders();
       
       showModalBottomSheet(
          context: context,
          backgroundColor: const Color(0xFF1E1E1E),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (ctx) {
             return SafeArea(
                child: Column(
                   mainAxisSize: MainAxisSize.min,
                   children: [
                      const Padding(
                         padding: EdgeInsets.all(16.0),
                         child: Text("Déplacer vers...", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                      if (folders.isEmpty)
                         const Padding(
                           padding: EdgeInsets.all(16.0),
                           child: Text("Aucun dossier existant.", style: TextStyle(color: Colors.white54)),
                         ),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ...folders.map((f) => ListTile(
                                 leading: const Icon(LucideIcons.folder, color: Colors.amberAccent),
                                 title: Text(f.name, style: const TextStyle(color: Colors.white)),
                                 onTap: () {
                                    context.read<BlockService>().updateBlock(block.copyWith(folderId: f.id));
                                    Navigator.pop(ctx);
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Déplacé dans ${f.name}')));
                                 },
                              )),
                              const Divider(color: Colors.white24),
                              ListTile(
                                 leading: const Icon(LucideIcons.home, color: Colors.white54),
                                 title: const Text("Retirer du dossier (Racine)", style: TextStyle(color: Colors.white)),
                                 onTap: () {
                                    context.read<BlockService>().updateBlock(block.copyWith(clearFolder: true));
                                    Navigator.pop(ctx);
                                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Déplacé à la racine')));
                                 }
                              )
                            ]
                          )
                        )
                      )
                   ]
                )
             );
          }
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
    
    // UI visible ideas: Root block OR Active modules, AND no assigned folder
    final visibleUserBlocks = allBlocks.where((b) => (b.accentColor == null || b.ideaStatus == 1) && b.folderId == null).toList();
    final systemBlocks = allBlocks.where((b) => b.accentColor != null).toList();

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
          : const Text('Pék'),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          if (!_isSearching) ...[
            IconButton(
              icon: const Icon(LucideIcons.folderPlus),
              color: Colors.amberAccent,
              onPressed: () => _showCreateFolderDialog(context),
              tooltip: "Nouveau Dossier",
            ),
            IconButton(
              icon: const Icon(LucideIcons.search),
              onPressed: () {
                setState(() {
                  _isSearching = true;
                });
              },
            ),
          ],
            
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
          // SINGLE UNIFIED SCROLL SPACE: Folders + Pensées
          Expanded(
            child: Builder(
              builder: (context) {
                final allFolders = context.watch<BlockService>().getIdeaFolders();
                
                // Filter folders if searching, and STRICTLY filter out sub-folders for the root view
                final rootFolders = allFolders.where((f) => f.parentFolderId == null).toList();
                final activeFolders = _searchQuery.isEmpty 
                    ? rootFolders 
                    : rootFolders.where((f) => f.name.toLowerCase().contains(_searchQuery.toLowerCase())).toList();

                List<dynamic> finalResults = [];

                if (_searchQuery.isEmpty) {
                  // Organic Sort: Fetch directly from BlockService which maintains root.childrenIds order
                  finalResults = context.watch<BlockService>().getOrganicRootChildren();
                } else {
                  // Omni-Search results + Matching Folders
                  final searchMaps = context.read<BlockService>().searchOmni(_searchQuery, visibleUserBlocks);
                  // Folders don't have "scores" in the same way, we just put matching folders at the top for now
                  // or sort them by pin if needed. Let's just prepend matching folders and sort the whole thing by pin.
                  final combined = <dynamic>[...activeFolders, ...searchMaps];
                  
                  combined.sort((a, b) {
                     // Get pinnedAt and score
                     DateTime? pinA = a is IdeaFolder ? a.pinnedAt : (a['block'] as model.Block).pinnedAt;
                     DateTime? pinB = b is IdeaFolder ? b.pinnedAt : (b['block'] as model.Block).pinnedAt;
                     
                     if (pinA != null && pinB != null) return pinB.compareTo(pinA);
                     if (pinA != null) return -1;
                     if (pinB != null) return 1;
                     
                     // If both unpinned, prioritize Search Score for blocks, Folders stay on top
                     int scoreA = a is IdeaFolder ? 3 : a['score'] as int;
                     int scoreB = b is IdeaFolder ? 3 : b['score'] as int;
                     return scoreB.compareTo(scoreA); // Descending score
                  });
                  
                  finalResults = combined;
                }

                return CustomScrollView(
                  slivers: [
                    // TOP SPACER
                    const SliverToBoxAdapter(child: SizedBox(height: 8)),

                    // ── ORGANIC LIST: FOLDERS AND PENSÉES ──────────────────────
                    SliverReorderableList(
                      itemCount: finalResults.length,
                      onReorderStart: (index) => HapticFeedback.heavyImpact(),
                      onReorderEnd: (index) => HapticFeedback.lightImpact(),
                      proxyDecorator: (child, index, animation) {
                        return AnimatedBuilder(
                          animation: animation,
                          builder: (context, child) {
                            return Material(
                              color: Colors.transparent, // Avoid white background flash
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.6 * animation.value),
                                      blurRadius: 15 * animation.value,
                                      spreadRadius: 2 * animation.value,
                                      offset: Offset(0, 8 * animation.value), // Shadow descends
                                    ),
                                  ],
                                ),
                                // Slight zoom to simulate physical lifting
                                child: Transform.scale(
                                  scale: 1.0 + (0.03 * animation.value),
                                  child: child,
                                ),
                              ),
                            );
                          },
                          child: child,
                        );
                      },
                      onReorder: (oldIndex, newIndex) {
                        if (_searchQuery.isNotEmpty) return; // Disable reordering when searching

                        if (oldIndex < newIndex) newIndex -= 1;
                        if (oldIndex == newIndex) return;

                        final movedItem = finalResults[oldIndex];
                        final isMovedPinned = movedItem is IdeaFolder 
                            ? movedItem.pinnedAt != null 
                            : (movedItem as Map)['block'].pinnedAt != null;
                            
                        if (isMovedPinned) {
                           // For now, ignore reordering pinned items among themselves if it's too complex,
                           // but actually, reorderRootOrganic handles their exact positions in the DB.
                           // Their visual pinning will override their DB order, so we prevent dragging pinned items to avoid confusion.
                           return; 
                        }

                        if (newIndex >= finalResults.length) newIndex = finalResults.length - 1;
                        final targetItem = finalResults[newIndex];
                        final isTargetPinned = targetItem is IdeaFolder 
                            ? targetItem.pinnedAt != null 
                            : (targetItem as Map)['block'].pinnedAt != null;

                        final movedId = movedItem is IdeaFolder 
                            ? movedItem.id 
                            : (movedItem as Map)['block'].id;
                        
                        String targetId;
                        bool placeAfter = oldIndex < newIndex;

                        if (isTargetPinned) {
                           // Find the first unpinned index instead to drop at the top
                           int firstUnpinned = finalResults.indexWhere((i) {
                               return (i is IdeaFolder ? i.pinnedAt : (i as Map)['block'].pinnedAt) == null;
                           });
                           if (firstUnpinned == -1) return;
                           
                           final actualTargetItem = finalResults[firstUnpinned];
                           targetId = actualTargetItem is IdeaFolder 
                               ? actualTargetItem.id 
                               : (actualTargetItem as Map)['block'].id;
                           placeAfter = false; // Always place before the first unpinned item
                        } else {
                           targetId = targetItem is IdeaFolder 
                               ? targetItem.id 
                               : (targetItem as Map)['block'].id;
                        }

                        context.read<BlockService>().reorderRootOrganic(movedId, targetId, placeAfter);
                      },
                      itemBuilder: (context, index) {
                        if (index >= finalResults.length) {
                           return const SizedBox.shrink(key: ValueKey('empty'));
                        }
                        
                        final item = finalResults[index];
                        
                        // IF FOLDER
                        if (item is IdeaFolder) {
                           int blockCount = allBlocks.where((b) => b.folderId == item.id && !b.isDeleted).length;
                           int subFolderCount = allFolders.where((f) => f.parentFolderId == item.id).length;
                           int totalCount = blockCount + subFolderCount;
                           
                           return _buildDragListener(
                             key: ValueKey('folder_${item.id}'),
                             index: index,
                             child: FolderListItem(
                               folder: item,
                               ideaCount: totalCount,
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
                        final mapInfo = item as Map<String, dynamic>;
                        final block = mapInfo['block'] as model.Block;
                        final snippet = mapInfo['snippet'] as String?;
                        
                        return _buildDragListener(
                          key: ValueKey('block_${block.id}'),
                          index: index,
                          child: Container(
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
                          ),
                        );
                      },
                    ),

                    // BOTTOM PADDING
                    const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ],
                );
              },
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
                     // ignore: unused_local_variable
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
                                               BlockService.getPlainText(block.content),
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
                                 
                                 // SHOWCASE TOGGLE
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () {
                                         context.read<BlockService>().toggleShowcase(block.id);
                                         HapticFeedback.selectionClick();
                                      },
                                      borderRadius: BorderRadius.circular(20),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                           color: (block.isShowcaseActive) 
                                              ? accentColor.withOpacity(0.15) 
                                              : Colors.transparent,
                                           borderRadius: BorderRadius.circular(12),
                                           border: (block.isShowcaseActive) 
                                              ? null
                                              : Border.all(color: Colors.grey.withOpacity(0.2)),
                                        ),
                                        child: Icon(
                                          (block.isShowcaseActive) ? LucideIcons.eye : LucideIcons.eyeOff,
                                          size: 16,
                                          color: (block.isShowcaseActive) ? accentColor : Colors.grey.withOpacity(0.5),
                                        ),
                                      ),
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
    return GlobalBottomInputField(
      controller: _quickInputController,
      focusNode: _inputFocusNode,
      hintText: 'Écrire une pensée...',
      onSubmitted: (value) => _submitBlock(),
      onSuffixPressed: _submitBlock,
      prefixWidget: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: IconButton(
          onPressed: () {
            Navigator.of(context).push(
              PageRouteBuilder(
                opaque: false,
                pageBuilder: (ctx, anim1, anim2) => const NeuralHub(),
                transitionsBuilder: (ctx, anim1, anim2, child) {
                  return FadeTransition(opacity: anim1, child: child);
                },
              ),
            );
          },
          icon: const Icon(LucideIcons.network), // Synapse / Network icon
          color: Theme.of(context).colorScheme.outline,
          tooltip: "Neural Hub",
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

// Biometric Toggle Widget
class _BiometricToggle extends StatefulWidget {
  const _BiometricToggle();

  @override
  State<_BiometricToggle> createState() => _BiometricToggleState();
}

class _BiometricToggleState extends State<_BiometricToggle> {
  bool _isEnabled = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    final enabled = await BiometricService().isBiometricEnabled();
    if (mounted) {
      setState(() {
        _isEnabled = enabled;
        _isLoading = false;
      });
    }
  }

  Future<void> _handleToggle(bool value) async {
    if (value) {
      // Enabling: Test authentication first
      setState(() => _isLoading = true);
      
      final success = await BiometricService().testAndEnable();
      
      if (mounted) {
        setState(() {
          _isEnabled = success;
          _isLoading = false;
        });
        
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Verrouillage biométrique activé'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Authentification échouée ou non disponible'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } else {
      // Disabling: Just save preference
      await BiometricService().disable();
      if (mounted) {
        setState(() => _isEnabled = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verrouillage biométrique désactivé'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: const Text('Verrouillage de l\'application'),
      subtitle: const Text('Demander l\'empreinte/visage au démarrage'),
      value: _isEnabled,
      onChanged: _isLoading ? null : _handleToggle,
      secondary: _isLoading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(LucideIcons.fingerprint),
    );
  }
}
