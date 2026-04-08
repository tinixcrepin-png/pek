import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // For Clipboard
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';
import '../models/reminder_model.dart';
import '../pages/block_page.dart'; // Required for navigation
import 'modules/reminder_config_sheet.dart';
import 'block_editor.dart';

class IdeaPlaylistItem extends StatelessWidget {
  final Block block;
  final bool isHighlighted;

  const IdeaPlaylistItem({
    super.key,
    required this.block,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textContent = BlockService.getPlainText(block.content);
    
    // Status config
    final statusConfig = _getStatusConfig(block.ideaStatus);
    final accentColor = statusConfig.color;

    // Check for existing reminder
    final blockService = context.watch<BlockService>();
    final reminders = blockService.getReminders(block.id);
    final existingReminder = reminders.cast<Reminder?>().firstWhere(
      (r) => r != null && !r.isCompleted,
      orElse: () => null,
    );
    final hasReminder = existingReminder != null;

    return Opacity(
      opacity: block.isActive ? 1.0 : 0.6,
      child: Dismissible(
        key: ValueKey('idea_${block.id}_${block.ideaStatus}'), // Force recreation on status change to reset swipe
        direction: DismissDirection.horizontal,
        
        // --- SWIPE BACKGROUNDS ---
        background: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.blueAccent.withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 24),
          child: const Icon(LucideIcons.play, color: Colors.blueAccent),
        ),
        secondaryBackground: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          child: const Icon(LucideIcons.checkCircle2, color: Colors.green),
        ),

        // --- SWIPE LOGIC ---
        confirmDismiss: (direction) async {
          HapticFeedback.lightImpact();
          if (direction == DismissDirection.startToEnd) {
            // Swipe Right -> En cours (1)
            if (block.ideaStatus != 1) {
              context.read<BlockService>().updateBlock(block.copyWith(ideaStatus: 1));
            }
          } else if (direction == DismissDirection.endToStart) {
            // Swipe Left -> Terminée (3)
            if (block.ideaStatus != 3) {
              context.read<BlockService>().updateBlock(block.copyWith(ideaStatus: 3));
            }
          }
          // Always return false so the item bounces back. 
          // The state update above will trigger a rebuild with the new status/color.
          return false; 
        },

        // --- VISUAL HERO ---
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), // Reduced margins (8px total between items)
          decoration: BoxDecoration(
            color: isHighlighted ? accentColor.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.02), // Extreme glassmorphism
            borderRadius: BorderRadius.circular(12), // Slightly softer edges
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)), // Very subtle border
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // STATUS INDICATOR (Minimalist Left Border)
                Container(
                  width: 3,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                  ),
                ),
                
                // MAIN CONTENT
                Expanded(
                  child: InkWell(
                    onTap: () => _openEditor(context),
                    onLongPress: () {
                      HapticFeedback.mediumImpact();
                      _showIdeaMenu(context);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              textContent.isEmpty ? 'Nouvelle idée...' : textContent,
                              style: TextStyle(
                                fontSize: 16, // Good readable size
                                fontWeight: FontWeight.w400,
                                height: 1.5, // Airy line height
                                color: block.ideaStatus == 3 ? Colors.white54 : Colors.white.withOpacity(0.95), // Dim if done
                                decoration: block.ideaStatus == 3 ? TextDecoration.lineThrough : null,
                                decorationColor: Colors.white24,
                              ),
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          
                          // REMINDER ICON (Discreet)
                          if (hasReminder)
                            Padding(
                              padding: const EdgeInsets.only(left: 12),
                              child: Icon(
                                LucideIcons.bell,
                                size: 14,
                                color: existingReminder.importance == ReminderImportance.urgent 
                                    ? Colors.orangeAccent 
                                    : (isDark ? Colors.white30 : Colors.black38),
                              ),
                            ),
                          
                          // PIN ICON (Discreet amber dot)
                          if (block.pinnedAt != null)
                            const Padding(
                              padding: EdgeInsets.only(left: 8),
                              child: Icon(
                                LucideIcons.pin,
                                size: 13,
                                color: Colors.amber,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                  
                // GREEN DOT MENU SUB-SECTION
                InkWell(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    _showIdeaMenu(context);
                  },
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16, left: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.green.shade400,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.green.withOpacity(0.3),
                                blurRadius: 4,
                              )
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showIdeaMenu(BuildContext context) {
    final blockService = context.read<BlockService>();
    final reminders = blockService.getReminders(block.id);
    final existingReminder = reminders.cast<Reminder?>().firstWhere(
      (r) => r != null && !r.isCompleted,
      orElse: () => null,
    );
    final hasReminder = existingReminder != null;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Status Action
            ListTile(
              leading: const Icon(LucideIcons.clock, color: Colors.blueGrey),
              title: const Text('Mettre en attente', style: TextStyle(color: Colors.white)),
              onTap: () {
                context.read<BlockService>().updateBlock(block.copyWith(ideaStatus: 0));
                Navigator.pop(sheetCtx);
              },
            ),
            // Pin / Unpin
            ListTile(
              leading: Icon(
                block.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin,
                color: Colors.amber,
              ),
              title: Text(
                block.pinnedAt != null ? 'Désépingler' : 'Épingler en haut',
                style: const TextStyle(color: Colors.amber),
              ),
              onTap: () {
                if (block.pinnedAt != null) {
                  blockService.updateBlock(block.copyWith(clearPin: true));
                } else {
                  blockService.updateBlock(block.copyWith(pinnedAt: DateTime.now()));
                }
                Navigator.pop(sheetCtx);
              },
            ),

            // Actions standards
            ListTile(
              leading: Icon(
                LucideIcons.bell,
                color: hasReminder ? Colors.blueAccent : Colors.white54,
              ),
              title: Text(
                hasReminder ? 'Modifier le rappel' : 'Ajouter un rappel',
                style: const TextStyle(color: Colors.white),
              ),
              subtitle: hasReminder
                  ? Text('${existingReminder.importance.icon} ${existingReminder.importance.label}',
                      style: const TextStyle(fontSize: 12, color: Colors.white54))
                  : null,
              onTap: () {
                Navigator.pop(sheetCtx);
                ReminderConfigSheet.show(
                  context,
                  existingReminder: existingReminder,
                  onSave: (reminder) {
                    if (hasReminder) {
                      blockService.removeReminder(block.id, existingReminder.id);
                    }
                    blockService.addReminder(block.id, reminder);
                  },
                  onDelete: hasReminder
                      ? () => blockService.removeReminder(block.id, existingReminder.id)
                      : null,
                );
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.edit2, color: Colors.white54),
              title: const Text('Modifier le texte', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheetCtx);
                _openEditor(context);
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.copy, color: Colors.white54),
              title: const Text('Copier', style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(sheetCtx);
                final text = BlockService.getPlainText(block.content);
                await Clipboard.setData(ClipboardData(text: text));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Texte copié !"))
                  );
                }
              },
            ),
            // Delete
            ListTile(
              leading: const Icon(LucideIcons.trash2, color: Colors.redAccent),
              title: const Text('Supprimer', style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showDeleteConfirmation(context).then((confirmed) {
                   if (confirmed == true) {
                      blockService.moveToTrash(block.id);
                   }
                });
              },
            ),
          ],
        ),
      ),
    );
  }


  Future<bool?> _showDeleteConfirmation(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Supprimer l'idée ?"),
        content: const Text("Voulez-vous vraiment mettre cette idée à la corbeille ?"),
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

  void _openEditor(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlockPage(blockId: block.id),
      ),
    );
  }

  // _getPlainText removed in favor of BlockService.getPlainText

  _StatusConfig _getStatusConfig(int status) {
    switch (status) {
      case 1:
        return _StatusConfig(label: "EN COURS", icon: LucideIcons.playCircle, color: Colors.blueAccent);
      case 3:
        return _StatusConfig(label: "TERMINÉE", icon: LucideIcons.checkCircle, color: Colors.green);
      case 0:
      default:
        // Changed to a very subtle grey for "Attente" to not draw attention
        return _StatusConfig(label: "EN ATTENTE", icon: LucideIcons.clock, color: Colors.grey.shade400);
    }
  }
}

class _StatusConfig {
  final String label;
  final IconData icon;
  final Color color;

  _StatusConfig({required this.label, required this.icon, required this.color});
}
