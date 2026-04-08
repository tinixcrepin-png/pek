import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/services.dart';

import 'package:local_auth/local_auth.dart';
import '../models/idea_folder_model.dart';
import '../services/block_service.dart';
import '../services/biometric_service.dart';
import 'secure_folder_setup_sheet.dart';
import '../pages/secure_folder_unlock_screen.dart';

class FolderListItem extends StatelessWidget {
  final IdeaFolder folder;
  final int ideaCount;
  final VoidCallback onTap;

  const FolderListItem({
    super.key,
    required this.folder,
    required this.ideaCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blockService = context.watch<BlockService>();
    final bool isLocked = folder.isSecure && !blockService.isFolderUnlocked(folder.id);

    return Container(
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
                  if (value == 'rename') {
                     final ctrl = TextEditingController(text: folder.name);
                     showDialog(context: context, builder: (dCtx) => AlertDialog(
                        backgroundColor: const Color(0xFF1E1E1E),
                        title: const Text("Renommer le dossier", style: TextStyle(color: Colors.white)),
                        content: TextField(
                           controller: ctrl,
                           autofocus: true,
                           style: const TextStyle(color: Colors.white),
                        ),
                        actions: [
                           TextButton(onPressed: ()=>Navigator.pop(dCtx), child: const Text("Annuler")),
                           TextButton(
                              onPressed: () {
                                 context.read<BlockService>().updateIdeaFolder(folder.copyWith(name: ctrl.text.trim()));
                                 Navigator.pop(dCtx);
                              },
                              child: const Text("Sauvegarder", style: TextStyle(color: Colors.amberAccent)),
                           )
                        ],
                     ));
                  } else if (value == 'delete') {
                     final confirmed = await _showDeleteConfirmation(context);
                      if (confirmed == true) {
                        bool biometricBypassed = false;
                        if (folder.isSecure) {
                           final auth = LocalAuthentication();
                           bool canAuth = false;
                           try {
                              canAuth = await auth.canCheckBiometrics || await auth.isDeviceSupported();
                           } catch (_) {}
                           
                           if (canAuth) {
                              final didAuth = await BiometricService.runInternal(() => auth.authenticate(
                                 localizedReason: "Confirmez votre identité pour supprimer ce coffre-fort",
                                 persistAcrossBackgrounding: true,
                                 biometricOnly: false,
                              ));
                              if (!didAuth) {
                                 if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Authentification biométrique requise pour supprimer ce coffre.")));
                                 return;
                              }
                              biometricBypassed = true; // Auth confirmed — bypass lock check
                           } else {
                              // No biometrics on device — require folder to be unlocked
                              if (!context.read<BlockService>().isFolderUnlocked(folder.id)) {
                                 if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Déverrouillez le dossier avant de le supprimer.")));
                                 return;
                              }
                           }
                        }
                        if (context.mounted) {
                           try {
                              context.read<BlockService>().deleteIdeaFolder(folder.id, biometricBypassed: biometricBypassed);
                           } catch (e) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                           }
                        }
                      }
                  } else if (value == 'pin') {
                     context.read<BlockService>().toggleIdeaFolderPin(folder.id);
                     if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Dossier épinglé")));
                  } else if (value == 'unpin') {
                     context.read<BlockService>().toggleIdeaFolderPin(folder.id);
                     if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Dossier désépinglé")));
                  } else if (value == 'secure') {
                     SecureFolderSetupSheet.show(context, folder);
                  } else if (value == 'lock') {
                     context.read<BlockService>().lockFolder(folder.id);
                     if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Dossier verrouillé")));
                  }
                },
                color: const Color(0xFF2D2D2D), // Dark grey menu
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                itemBuilder: (context) => [
                  if (!folder.isSecure)
                     PopupMenuItem(
                        value: 'secure',
                        child: Row(
                           children: const [
                              Icon(LucideIcons.shieldCheck, size: 18, color: Colors.greenAccent),
                              SizedBox(width: 8),
                              Text('Sceller mes Secrets', style: TextStyle(color: Colors.white)),
                           ],
                        ),
                     )
                  else if (!isLocked)
                     PopupMenuItem(
                        value: 'lock',
                        child: Row(
                           children: const [
                              Icon(LucideIcons.lock, size: 18, color: Colors.orangeAccent),
                              SizedBox(width: 8),
                              Text('Verrouiller maintenant', style: TextStyle(color: Colors.white)),
                           ],
                        ),
                     ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: folder.pinnedAt != null ? 'unpin' : 'pin',
                    child: Row(
                      children: [
                        Icon(
                          folder.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin,
                          size: 18,
                          color: Colors.amber,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          folder.pinnedAt != null ? 'Désépingler' : 'Épingler en haut',
                          style: const TextStyle(color: Colors.amber),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: const [
                        Icon(LucideIcons.pencil, size: 18, color: Colors.white70),
                        SizedBox(width: 8),
                        Text('Renommer', style: TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: const [
                        Icon(LucideIcons.folderMinus, size: 18, color: Colors.amberAccent),
                        SizedBox(width: 8),
                        Text('Supprimer le dossier', style: TextStyle(color: Colors.amberAccent)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          Expanded(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              elevation: 0,
              shape: RoundedRectangleBorder(
                 borderRadius: BorderRadius.circular(12),
                 side: BorderSide(
                   color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                   width: 1.0
                 ),
              ),
              child: InkWell(
                onTap: () {
                   if (isLocked) {
                      Navigator.of(context).push(MaterialPageRoute(
                         builder: (_) => SecureFolderUnlockScreen(folder: folder)
                      ));
                   } else {
                      onTap();
                   }
                },
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                folder.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.layers,
                                      size: 11,
                                      color: isDark ? Colors.grey.shade600 : Colors.grey.shade400,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      "$ideaCount élément${ideaCount > 1 ? 's' : ''}",
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: isDark ? Colors.grey.shade500 : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Right side visual diff: Folder icon with number inside or next to it
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: folder.isSecure 
                              ? (isLocked ? Colors.redAccent.withOpacity(0.15) : Colors.greenAccent.withOpacity(0.15))
                              : Colors.amberAccent.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            if (folder.isSecure)
                               Icon(isLocked ? LucideIcons.lock : LucideIcons.unlock, color: isLocked ? Colors.redAccent : Colors.greenAccent, size: 16)
                            else
                               const Icon(LucideIcons.folder, color: Colors.amberAccent, size: 16),
                            const SizedBox(width: 6),
                            Text(
                              "$ideaCount",
                              style: TextStyle(
                                color: folder.isSecure 
                                    ? (isLocked ? Colors.redAccent : Colors.greenAccent)
                                    : Colors.amberAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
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
          ),
        ],
      ),
    );
  }

  Future<bool?> _showDeleteConfirmation(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('Supprimer ce dossier ?', style: TextStyle(color: Colors.white)),
        content: const Text(
            'Les pensées qu\'il contient ne seront pas effacées, elles reviendront simplement à l\'Accueil principal.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer le dossier', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }
}
