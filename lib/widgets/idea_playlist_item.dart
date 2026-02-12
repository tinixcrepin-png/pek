import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // For Clipboard
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';
import '../pages/block_page.dart'; // Required for navigation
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
    final textContent = _getPlainText(block.content);
    
    // Status config
    final statusConfig = _getStatusConfig(block.ideaStatus);
    final accentColor = statusConfig.color;

    return Opacity(
      opacity: block.isActive ? 1.0 : 0.6,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        elevation: block.isActive ? 2 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isHighlighted 
                ? accentColor 
                : (block.isActive 
                    ? accentColor.withOpacity(0.3) 
                    : (isDark ? Colors.grey.shade800 : Colors.grey.shade200)),
            width: isHighlighted ? 2 : 1,
          ),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: isHighlighted ? accentColor.withOpacity(0.05) : null,
          ),
          child: InkWell(
            onTap: () => _openEditor(context),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // HEADER: Status Badge Only
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusConfig.icon, size: 12, color: accentColor),
                          const SizedBox(width: 4),
                          Text(
                            statusConfig.label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: accentColor,
                            ),
                          ),
                        ],
                      ),
                      // GREEN DOT MENU
                      PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        iconSize: 16,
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
                            ],
                          ),
                        ),
                        onSelected: (value) async {
                          if (value == 'copy') {
                            final text = _getPlainText(block.content);
                            await Clipboard.setData(ClipboardData(text: text));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text("Contenu copié !"))
                              );
                            }
                          } else if (value == 'delete') {
                            final confirmed = await _showDeleteConfirmation(context);
                            if (confirmed == true) {
                              context.read<BlockService>().moveToTrash(block.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text("Idée mise à la corbeille"))
                                );
                              }
                            }
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            enabled: false,
                            height: 24,
                            child: Text("ACTIONS RAPIDES", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                          ),
                          const PopupMenuItem(
                            value: 'copy',
                            child: Row(
                              children: [
                                Icon(LucideIcons.copy, size: 16),
                                SizedBox(width: 8),
                                Text('Copier'),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            enabled: false,
                            height: 24,
                            child: Text("ACTIONS AVANCÉES", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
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
                    ],
                  ),
                ),
                
                const SizedBox(height: 12),
                
                // CONTENT PREVIEW
                Text(
                  textContent.isEmpty ? 'Nouvelle idée' : textContent,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: (isDark ? Colors.grey.shade600 : Colors.grey.shade400),
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // FOOTER: Status quick change
                const Divider(height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildStatusStep(context, 0, LucideIcons.clock, "Attente"), // Inactive
                    _buildStatusStep(context, 1, LucideIcons.play, "En cours"), // Active
                    _buildStatusStep(context, 3, LucideIcons.checkCircle2, "Terminée"), // Done
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  }

  Widget _buildStatusStep(BuildContext context, int status, IconData icon, String label) {
    final isSelected = block.ideaStatus == status;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          // If tapping "En cours", we just set status. Opening is done via card tap.
          context.read<BlockService>().updateBlock(
            block.copyWith(ideaStatus: status)
          );
        },
        child: Container(
          color: Colors.transparent, // Ensures the whole area is tappable
          padding: const EdgeInsets.symmetric(vertical: 8), // Add padding for larger target
          child: Column(
            children: [
              Icon(
                icon, 
                size: 20, // Slightly increase icon size
                color: isSelected 
                    ? _getStatusConfig(status).color 
                    : (isDark ? Colors.grey.shade700 : Colors.grey.shade300)
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10, // Slightly improved font size
                  color: isSelected 
                      ? _getStatusConfig(status).color 
                      : (isDark ? Colors.grey.shade600 : Colors.grey.shade400),
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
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
    // Open the block page for this idea
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlockPage(blockId: block.id),
      ),
    );
  }

  String _getPlainText(String content) {
    if (content.isEmpty) return '';
    try {
      final List<dynamic> json = jsonDecode(content);
      final buffer = StringBuffer();
      for (var op in json) {
        if (op['insert'] is String) {
          buffer.write(op['insert']);
        }
      }
      return buffer.toString().trim();
    } catch (e) {
      return content;
    }
  }

  _StatusConfig _getStatusConfig(int status) {
    switch (status) {
      case 1:
        return _StatusConfig(label: "EN COURS", icon: LucideIcons.playCircle, color: Colors.blue);
      case 3:
        return _StatusConfig(label: "TERMINÉ", icon: LucideIcons.checkCircle, color: Colors.green);
      case 0:
      default:
        return _StatusConfig(label: "EN ATTENTE", icon: LucideIcons.clock, color: Colors.grey);
    }
  }
}

class _StatusConfig {
  final String label;
  final IconData icon;
  final Color color;

  _StatusConfig({required this.label, required this.icon, required this.color});
}
