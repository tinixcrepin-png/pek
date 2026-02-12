import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../../models/reminder_model.dart';
import '../../services/block_service.dart';
import 'package:intl/intl.dart';

class ReminderModuleWidget extends StatelessWidget {
  final String blockId;
  final List<Reminder> reminders;

  const ReminderModuleWidget({
    super.key,
    required this.blockId,
    required this.reminders,
  });

  @override
  Widget build(BuildContext context) {
    if (reminders.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: reminders.map((reminder) => _buildReminderItem(context, reminder)).toList(),
      ),
    );
  }

  Widget _buildReminderItem(BuildContext context, Reminder reminder) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _getBackgroundColor(reminder.importance, context),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: _getBorderColor(reminder.importance, context),
          width: 0.5,
        ),
      ),
      child: Row(
        children: [
          // Importance icon (smaller)
          Text(
            reminder.importance.icon,
            style: const TextStyle(fontSize: 14),
          ),
          const SizedBox(width: 6),
          
          // Date/Time info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatDateTime(reminder),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    decoration: reminder.isCompleted ? TextDecoration.lineThrough : null,
                    color: reminder.isCompleted ? Colors.grey : null,
                  ),
                ),
                if (reminder.scheduledAt != null)
                  Text(
                    'Programmé: ${DateFormat('dd/MM à HH:mm').format(reminder.scheduledAt!)}',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.grey[500],
                    ),
                  ),
              ],
            ),
          ),
          
          // Actions (more compact)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!reminder.isCompleted)
                InkWell(
                  onTap: () => _completeReminder(context, reminder),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.check,
                      size: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                ),
              PopupMenuButton<String>(
                icon: Icon(
                  LucideIcons.moreVertical,
                  size: 14,
                  color: Colors.grey[600],
                ),
                padding: EdgeInsets.zero,
                iconSize: 14,
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(LucideIcons.edit, size: 14),
                        SizedBox(width: 6),
                        Text('Modifier', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(LucideIcons.trash2, size: 14),
                        SizedBox(width: 6),
                        Text('Supprimer', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ],
                onSelected: (value) {
                  if (value == 'delete') {
                    _deleteReminder(context, reminder);
                  } else if (value == 'edit') {
                    // TODO: Open edit sheet
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDateTime(Reminder reminder) {
    if (reminder.date != null && reminder.time != null) {
      return '${DateFormat('dd/MM/yyyy').format(reminder.date!)} à ${reminder.time}';
    } else if (reminder.date != null) {
      return DateFormat('dd/MM/yyyy').format(reminder.date!);
    } else if (reminder.time != null) {
      return 'Aujourd\'hui à ${reminder.time}';
    }
    return 'Rappel ${reminder.importance.label}';
  }

  Color _getBackgroundColor(ReminderImportance importance, BuildContext context) {
    switch (importance) {
      case ReminderImportance.normal:
        return Colors.blue.withOpacity(0.03);
      case ReminderImportance.important:
        return Colors.orange.withOpacity(0.03);
      case ReminderImportance.urgent:
        return Colors.red.withOpacity(0.03);
    }
  }

  Color _getBorderColor(ReminderImportance importance, BuildContext context) {
    switch (importance) {
      case ReminderImportance.normal:
        return Colors.blue.withOpacity(0.2);
      case ReminderImportance.important:
        return Colors.orange.withOpacity(0.2);
      case ReminderImportance.urgent:
        return Colors.red.withOpacity(0.2);
    }
  }

  void _completeReminder(BuildContext context, Reminder reminder) {
    // TODO: Implement complete reminder
    context.read<BlockService>().completeReminder(blockId, reminder.id);
  }

  void _deleteReminder(BuildContext context, Reminder reminder) {
    context.read<BlockService>().removeReminder(blockId, reminder.id);
  }
}
