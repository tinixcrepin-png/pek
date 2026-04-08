import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import '../models/block_model.dart';
import '../services/block_service.dart';
import '../services/biometric_service.dart';
import 'modules/reminder_config_sheet.dart';
import '../models/reminder_model.dart';
import 'sample_item.dart';
import 'audio_recorder_toolbar.dart';
import 'modules/universal_recurrence_sheet.dart';

class GreenDotMenu extends StatelessWidget {
  final Block block;
  final bool isRoot;
  final bool isHeading;
  final bool isQuote;
  final VoidCallback? onTogglePruning;

  const GreenDotMenu({
    super.key,
    required this.block,
    this.isRoot = false,
    this.isHeading = false,
    this.isQuote = false,
    this.onTogglePruning,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (details) {
        final position = RelativeRect.fromLTRB(
          details.globalPosition.dx,
          details.globalPosition.dy,
          details.globalPosition.dx,
          details.globalPosition.dy,
        );
        
        showMenu(
          context: context,
          position: position,
          items: <PopupMenuEntry<String>>[
            // SECTION: Actions Rapides
            const PopupMenuItem(
              enabled: false,
              height: 24,
              child: Text("ACTIONS RAPIDES", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
            ),
            
            // Add photos option for samples
            if (block.type == BlockType.sample)
              PopupMenuItem(
                child: const Row(children: [Icon(LucideIcons.imagePlus, size: 16, color: Colors.cyan), SizedBox(width: 8), Text('Ajouter des photos', style: TextStyle(color: Colors.cyan))]),
                onTap: () {
                  Future.delayed(Duration.zero, () async {
                    if (context.mounted) await _addPhotosToSample(context, block);
                  });
                },
              ),
            
            // Add audio option for samples
            if (block.type == BlockType.sample)
              PopupMenuItem(
                child: const Row(children: [Icon(LucideIcons.music, size: 16, color: Colors.purpleAccent), SizedBox(width: 8), Text('Ajouter un audio', style: TextStyle(color: Colors.purpleAccent))]),
                onTap: () {
                  Future.delayed(Duration.zero, () {
                    if (context.mounted) _showAudioChoiceDialog(context, block);
                  });
                },
              ),

            if (block.type == BlockType.sample)
              PopupMenuItem(
                child: const Row(children: [Icon(LucideIcons.scissors, size: 16, color: Colors.orangeAccent), SizedBox(width: 8), Text('Gérer les médias', style: TextStyle(color: Colors.orangeAccent))]),
                onTap: () {
                   Future.delayed(Duration.zero, () {
                     if (context.mounted) {
                       context.read<BlockService>().togglePruningMode();
                     }
                   });
                },
              ),

            // Forcer le re-déchiffrement (si image brisée)
            if (block.type == BlockType.sample)
              PopupMenuItem(
                child: const Row(children: [Icon(Icons.refresh, size: 16, color: Colors.tealAccent), SizedBox(width: 8), Text('Forcer le déchiffrement', style: TextStyle(color: Colors.tealAccent))]),
                onTap: () {
                  Future.delayed(Duration.zero, () {
                    if (context.mounted) {
                      // Vider le cache du SampleItem correspondant et relancer le déchiffrement
                      final state = sampleItemRegistry[block.id];
                      if (state != null) {
                        state.forceRedecryptAll();
                      } else {
                        // Fallback : notifyListeners pour forcer un rebuild
                        context.read<BlockService>().notifyListeners();
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Déchiffrement relancé'), duration: Duration(seconds: 2)),
                      );
                    }
                  });
                },
              ),            
            PopupMenuItem(
              child: const Row(children: [Icon(LucideIcons.copy, size: 16), SizedBox(width: 8), Text('Copier')]),
              onTap: () {
                 Future.delayed(Duration.zero, () async { 
                    final text = BlockService.getPlainText(block.content);
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) {
                       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Contenu copié !")));
                    }
                 });
              },
            ),
            PopupMenuItem(
              enabled: block.checklist == null || block.checklist!.isEmpty,
              child: const Row(children: [Icon(LucideIcons.list, size: 16), SizedBox(width: 8), Text('Checklist')]),
              onTap: () => context.read<BlockService>().addChecklistItem(block.id, ''),
            ),
            
            // --- NEW: MOVE TO FOLDER (ONLY FOR ROOT NOTE) ---
            if (isRoot) ...[
              const PopupMenuDivider(),
              PopupMenuItem(
                child: const Row(
                  children: [
                    Icon(LucideIcons.folderInput, size: 16, color: Colors.amberAccent),
                    SizedBox(width: 8),
                    Text('Déplacer vers un dossier', style: TextStyle(color: Colors.amberAccent)),
                  ],
                ),
                onTap: () {
                  Future.delayed(Duration.zero, () {
                    if (context.mounted) _showMoveToFolderDialog(context);
                  });
                },
              ),
            ],

            const PopupMenuDivider(),
            
            const PopupMenuItem(
              enabled: false,
              height: 24,
              child: Text("ACTIONS AVANCÉES", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
            ),
            PopupMenuItem(
              child: const Row(children: [Icon(LucideIcons.bell, size: 16), SizedBox(width: 8), Text('Rappel')]),
              onTap: () => Future.delayed(Duration.zero, () => _showReminderConfig(context)),
            ),
            PopupMenuItem(
              child: Row(children: [
                Icon(LucideIcons.repeat, size: 16, color: (block.metadata?['recurrence'] != null) ? Colors.cyanAccent : Colors.white), 
                const SizedBox(width: 8), 
                Text('Tâche Récurrente', style: TextStyle(color: (block.metadata?['recurrence'] != null) ? Colors.cyanAccent : Colors.white))
              ]),
              onTap: () => Future.delayed(Duration.zero, () => _showRecurrenceConfig(context)),
            ),
            // PIN / UNPIN
            if (!isRoot)
              PopupMenuItem(
                child: Row(children: [
                  Icon(block.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin, size: 16, color: Colors.amber),
                  const SizedBox(width: 8),
                  Text(block.pinnedAt != null ? 'Désépingler' : 'Épingler', style: const TextStyle(color: Colors.amber)),
                ]),
                onTap: () {
                  Future.delayed(Duration.zero, () {
                    if (context.mounted) {
                      if (block.pinnedAt != null) {
                        context.read<BlockService>().updateBlock(block.copyWith(clearPin: true));
                      } else {
                        context.read<BlockService>().updateBlock(block.copyWith(pinnedAt: DateTime.now()));
                      }
                    }
                  });
                },
              ),
            // Put on Hold (Move to Ideas) - Only for ordinary notes (root parent, not idea playlist/root itself)
            if (block.parentId == 'root' && block.layoutMode != 'idea_playlist' && !isRoot)
              PopupMenuItem(
                child: const Row(children: [Icon(LucideIcons.clock, size: 16, color: Colors.orange), SizedBox(width: 8), Text('Mettre en attente')]),
                onTap: () {
                   Future.delayed(Duration.zero, () {
                     if (context.mounted) {
                        context.read<BlockService>().moveToIdeas(block.id);
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Déplacée dans Idées (En attente)")));
                     }
                   });
                },
              ),
            if (!isRoot)
              PopupMenuItem(
                child: const Row(children: [Icon(LucideIcons.trash2, size: 16, color: Colors.red), SizedBox(width: 8), Text('Supprimer', style: TextStyle(color: Colors.red))]),
                onTap: () async {
                   final confirmed = await _showDeleteConfirmation(context);
                   if (confirmed == true && context.mounted) {
                     context.read<BlockService>().moveToTrash(block.id);
                   }
                },
              ),
          ],
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(top: 2, right: 12, left: 4),
        child: Icon(
          isHeading ? LucideIcons.hash : (isQuote ? LucideIcons.quote : LucideIcons.dot),
          size: 20, 
          color: block.isCompleted ? Colors.green : Colors.green[600],
        ),
      ),
    );
  }

  // Helpers copied/adapted from BlockContentWidget
  // _getPlainText removed in favor of BlockService.getPlainText

  void _showMoveToFolderDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true, // Allow for keyboard if creation dialog is built-in
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        // Use a StatefulBuilder if we want to update the list, or better, just rely on context.watch using a surrounding widget.
        // For simplicity, dialog is rebuilt when closed/reopened.
        final folders = ctx.watch<BlockService>().getIdeaFolders();
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text("Déplacer la pensée vers...", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                
                // CREATE NEW FOLDER
                ListTile(
                  leading: const Icon(LucideIcons.folderPlus, color: Colors.amberAccent),
                  title: const Text('Créer un nouveau dossier', style: TextStyle(color: Colors.amberAccent)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showCreateFolderAndMoveDialog(context);
                  },
                ),
                
                const Divider(color: Colors.white12),

                if (folders.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Text("Aucun dossier existant.", style: TextStyle(color: Colors.white54)),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: folders.length,
                      itemBuilder: (context, index) {
                        final folder = folders[index];
                        return ListTile(
                          leading: const Icon(LucideIcons.folder, color: Colors.amberAccent),
                          title: Text(folder.name, style: const TextStyle(color: Colors.white)),
                          onTap: () {
                            context.read<BlockService>().updateBlock(block.copyWith(folderId: folder.id));
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Déplacé dans ${folder.name}')));
                          },
                        );
                      },
                    ),
                  ),

                // REMOVE FROM FOLDER
                if (block.folderId != null) ...[
                  const Divider(color: Colors.white12),
                  ListTile(
                    leading: const Icon(LucideIcons.folderMinus, color: Colors.white54),
                    title: const Text('Retirer du dossier (Racine)', style: TextStyle(color: Colors.white54)),
                    onTap: () {
                      context.read<BlockService>().updateBlock(block.copyWith(clearFolder: true));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Déplacé à la racine')));
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showCreateFolderAndMoveDialog(BuildContext context) {
      final ctrl = TextEditingController();
      showDialog(
        context: context,
        builder: (dCtx) => AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: const Text('Nouveau Dossier', style: TextStyle(color: Colors.white)),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'Nom du dossier...',
              hintStyle: TextStyle(color: Colors.white54),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.amberAccent)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Annuler', style: TextStyle(color: Colors.white54)),
            ),
            TextButton(
              onPressed: () async {
                final name = ctrl.text.trim();
                if (name.isNotEmpty) {
                  final newFolder = await context.read<BlockService>().createIdeaFolder(name);
                  if (context.mounted) {
                    context.read<BlockService>().updateBlock(block.copyWith(folderId: newFolder.id));
                    Navigator.pop(dCtx);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Déplacé dans $name')));
                  }
                }
              },
              child: const Text('Créer et Déplacer', style: TextStyle(color: Colors.amberAccent)),
            ),
          ],
        ),
      );
  }

  Future<void> _showReminderConfig(BuildContext context) async {
    final reminder = await showModalBottomSheet<Reminder>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const ReminderConfigSheet(),
    );

    if (reminder != null && context.mounted) {
      context.read<BlockService>().addReminder(block.id, reminder);
    }
  }

  Future<void> _showRecurrenceConfig(BuildContext context) async {
    await UniversalRecurrenceSheet.show(
      context,
      block: block,
      accentColor: const Color(0xFF00C853), // Green for recurring
    );
  }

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

  Future<void> _addPhotosToSample(BuildContext context, Block block) async {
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

      if (images.isNotEmpty && context.mounted) {
        final newFilePaths = images.map((img) => img.path).toList();
        await context.read<BlockService>().addFilesToSample(block.id, newFilePaths);
      }
    } on FolderLockedException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('🔒 ${e.message}'), backgroundColor: Colors.orange),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _addAudioToSample(BuildContext context, Block block) async {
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

      if (result != null && result.files.isNotEmpty && context.mounted) {
        final audioPath = result.files.first.path;
        if (audioPath != null) {
          final blockService = context.read<BlockService>();
          await blockService.addFilesToSample(block.id, [audioPath]);
          blockService.notifyListeners();
        }
      }
    } on FolderLockedException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('🔒 ${e.message}'), backgroundColor: Colors.orange),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Erreur: $e'), backgroundColor: Colors.red, duration: const Duration(seconds: 4)),
        );
      }
    }
  }

  void _showAudioChoiceDialog(BuildContext context, Block block) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text("Ajouter un audio", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(LucideIcons.folder, color: Colors.purple),
            title: const Text('Importer un fichier', style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _addAudioToSample(context, block);
            },
          ),
          ListTile(
            leading: const Icon(LucideIcons.mic, color: Colors.redAccent),
            title: const Text('Enregistrer un mémo vocal', style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _showDictaphoneSheet(context, block);
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  void _showDictaphoneSheet(BuildContext context, Block block) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: AudioRecorderToolbar(
          onFinished: (path) async {
            Navigator.pop(ctx);
            if (path != null) {
               final blockService = context.read<BlockService>();
               await blockService.addFilesToSample(block.id, [path]);
               blockService.notifyListeners();
               
               // Nettoyage absolu du brut
               try {
                 final rawFile = File(path);
                 if (rawFile.existsSync()) rawFile.deleteSync();
               } catch (e) {
                 debugPrint('Erreur nettoyage temp file: $e');
               }
            }
          },
          onCancel: () {
            Navigator.pop(ctx);
          },
        ),
      ),
    );
  }
}