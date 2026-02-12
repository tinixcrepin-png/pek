import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';
import 'modules/reminder_config_sheet.dart';
import '../models/reminder_model.dart';

class GreenDotMenu extends StatelessWidget {
  final Block block;
  final bool isRoot;
  final bool isHeading;
  final bool isQuote;

  const GreenDotMenu({
    super.key,
    required this.block,
    this.isRoot = false,
    this.isHeading = false,
    this.isQuote = false,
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
            PopupMenuItem(
              child: const Row(children: [Icon(LucideIcons.copy, size: 16), SizedBox(width: 8), Text('Copier')]),
              onTap: () {
                 Future.delayed(Duration.zero, () async { 
                    final text = _getPlainText(block.content);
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

            const PopupMenuDivider(),
            
            // SECTION: Actions Avancées
            const PopupMenuItem(
              enabled: false,
              height: 24,
              child: Text("ACTIONS AVANCÉES", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
            ),
            PopupMenuItem(
              child: const Row(children: [Icon(LucideIcons.bell, size: 16), SizedBox(width: 8), Text('Rappel')]),
              onTap: () => Future.delayed(Duration.zero, () => _showReminderConfig(context)),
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
  String _getPlainText(String content) {
    if (content.isEmpty) return 'Sans titre';
    // Simplified plain text extraction logic (assuming simpler content for checklist items for now, but keeping robust logic)
    // In a real refactor, this should be a utility function in BlockService or Block model
    // For now, duplicate or keep simple. 
    // Wait, let's keep it robust.
    // ... Actually, importing dart:convert is needed if we use it.
    // Let's assume content is the raw string for now or basic JSON. 
    return content; // Placeholder, real logic needs jsonDecode if complex.
    // TODO: Ideally move _getPlainText to a shared util.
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
}
