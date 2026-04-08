import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/block_model.dart';
import '../services/block_service.dart';
import '../services/export_service.dart';

class PenseeGreenDotMenu extends StatelessWidget {
  final Block block;

  const PenseeGreenDotMenu({
    super.key, 
    required this.block,
  });

  Future<bool?> _showDeleteConfirmation(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Mettre à la corbeille ?"),
        content: const Text("Voulez-vous vraiment supprimer cette pensée ?"),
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

  void _showMoveToFolderDialog(BuildContext context, Block block) {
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
                              ...folders.map((f) {
                                 final isLocked = f.isSecure && !context.read<BlockService>().isFolderUnlocked(f.id);
                                 return ListTile(
                                   leading: Icon(
                                       f.isSecure ? (isLocked ? LucideIcons.lock : LucideIcons.unlock) : LucideIcons.folder, 
                                       color: f.isSecure ? (isLocked ? Colors.redAccent : Colors.greenAccent) : Colors.amberAccent
                                   ),
                                   title: Text(f.name, style: const TextStyle(color: Colors.white)),
                                   onTap: () {
                                      if (isLocked) {
                                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Déverrouillez ce dossier depuis l\'accueil avant d\'y ajouter des notes.')));
                                          return;
                                      }
                                      context.read<BlockService>().updateBlock(block.copyWith(folderId: f.id));
                                      Navigator.pop(ctx);
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Déplacé dans ${f.name}')));
                                   },
                                 );
                              }),
                              // The option to remove from folder is only relevant if it's currently inside a folder.
                              if (block.folderId != null) ...[
                                const Divider(color: Colors.white24),
                                ListTile(
                                   leading: const Icon(LucideIcons.home, color: Colors.white54),
                                   title: const Text("Retirer du dossier (Mettre à l'accueil)", style: TextStyle(color: Colors.white)),
                                   onTap: () {
                                      context.read<BlockService>().updateBlock(block.copyWith(clearFolder: true));
                                      Navigator.pop(ctx);
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Replacé à l'accueil")));
                                   }
                                )
                              ]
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

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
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
        } else if (value == 'pin') {
           context.read<BlockService>().updateBlock(block.copyWith(pinnedAt: DateTime.now()));
           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Épinglé en haut !"), duration: Duration(seconds: 1)));
         } else if (value == 'unpin') {
           context.read<BlockService>().updateBlock(block.copyWith(clearPin: true));
           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Désépinglé"), duration: Duration(seconds: 1)));
         } else if (value == 'move_folder') {
           _showMoveToFolderDialog(context, block);
         }
      },
      itemBuilder: (context) => [
        // PIN / UNPIN - Always first for quick access
        PopupMenuItem(
          value: block.pinnedAt != null ? 'unpin' : 'pin',
          child: Row(
            children: [
              Icon(
                block.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin,
                size: 16,
                color: Colors.amber,
              ),
              const SizedBox(width: 8),
              Text(
                block.pinnedAt != null ? 'Désépingler' : 'Épingler en haut',
                style: const TextStyle(color: Colors.amber),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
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
       const PopupMenuDivider(),
       PopupMenuItem(
         value: 'move_folder',
         child: Row(
           children: [
             Icon(block.folderId != null ? LucideIcons.folderInput : LucideIcons.folderPlus, size: 16, color: Colors.amberAccent),
             const SizedBox(width: 8),
             Text(block.folderId != null ? 'Gérer le dossier' : 'Déplacer dans un dossier', style: const TextStyle(color: Colors.amberAccent)),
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
    );
  }
}
