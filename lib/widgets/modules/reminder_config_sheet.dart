import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../models/reminder_model.dart';

class ReminderConfigSheet extends StatefulWidget {
  final Reminder? existingReminder;
  final String? itemId; // Optional: link to a specific item (e.g., ChecklistItem)
  final Function(Reminder)? onSave;
  final Function()? onDelete;

  const ReminderConfigSheet({
    super.key,
    this.existingReminder,
    this.itemId,
    this.onSave,
    this.onDelete,
  });

  /// Universal static method to show the reminder sheet from anywhere
  static Future<void> show(BuildContext context, {
    Reminder? existingReminder,
    String? itemId,
    required Function(Reminder) onSave,
    Function()? onDelete,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ReminderConfigSheet(
        existingReminder: existingReminder,
        itemId: itemId,
        onSave: onSave,
        onDelete: existingReminder != null ? onDelete : null,
      ),
    );
  }

  @override
  State<ReminderConfigSheet> createState() => _ReminderConfigSheetState();
}

class _ReminderConfigSheetState extends State<ReminderConfigSheet> {
  ReminderImportance _importance = ReminderImportance.normal;
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  @override
  void initState() {
    super.initState();
    if (widget.existingReminder != null) {
      _importance = widget.existingReminder!.importance;
      _selectedDate = widget.existingReminder!.date;
      if (widget.existingReminder!.time != null) {
        final parts = widget.existingReminder!.time!.split(':');
        _selectedTime = TimeOfDay(
          hour: int.parse(parts[0]),
          minute: int.parse(parts[1]),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingReminder != null;
    
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              
              // Header
              Row(
                children: [
                  const Icon(LucideIcons.bell, size: 24, color: Colors.white),
                  const SizedBox(width: 12),
                  Text(
                    isEdit ? 'Modifier le rappel' : 'Nouveau rappel',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Importance selection
              const Text(
                'Importance',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: ReminderImportance.values.map((importance) {
                  final isSelected = _importance == importance;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _buildImportanceChip(importance, isSelected),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),

              // Date selection
              const Text(
                'Date (optionnel)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(LucideIcons.calendar, size: 18),
                label: Text(
                  _selectedDate == null
                      ? 'Choisir une date'
                      : '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              if (_selectedDate != null) ...[
                const SizedBox(height: 8),
                _buildAppearancePreview(),
                TextButton.icon(
                  onPressed: () => setState(() => _selectedDate = null),
                  icon: const Icon(LucideIcons.x, size: 16),
                  label: const Text('Retirer la date'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.grey,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Time selection
              const Text(
                'Heure (optionnel)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(LucideIcons.clock, size: 18),
                label: Text(
                  _selectedTime == null
                      ? 'Choisir une heure'
                      : '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              if (_selectedTime != null)
                TextButton.icon(
                  onPressed: () => setState(() => _selectedTime = null),
                  icon: const Icon(LucideIcons.x, size: 16),
                  label: const Text('Retirer l\'heure'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.grey,
                  ),
                ),
              const SizedBox(height: 24),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white54,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _canCreate ? _saveReminder : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.blueAccent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(isEdit ? 'Mettre à jour' : 'Créer'),
                    ),
                  ),
                ],
              ),
              
              // Delete button (only for existing reminders)
              if (isEdit && widget.onDelete != null) ...[
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: () {
                    widget.onDelete!();
                    Navigator.pop(context);
                  },
                  icon: const Icon(LucideIcons.trash2, size: 18, color: Colors.redAccent),
                  label: const Text('Supprimer le rappel', style: TextStyle(color: Colors.redAccent)),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImportanceChip(ReminderImportance importance, bool isSelected) {
    return InkWell(
      onTap: () => setState(() => _importance = importance),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? _getImportanceColor(importance).withOpacity(0.15) : Colors.white.withOpacity(0.05),
          border: Border.all(
            color: isSelected ? _getImportanceColor(importance) : Colors.white24,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              importance.icon,
              style: const TextStyle(fontSize: 20),
            ),
            const SizedBox(height: 4),
            Text(
              importance.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                color: isSelected ? _getImportanceColor(importance) : Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getImportanceColor(ReminderImportance importance) {
    switch (importance) {
      case ReminderImportance.normal:
        return Colors.blue;
      case ReminderImportance.important:
        return Colors.orange;
      case ReminderImportance.urgent:
        return Colors.red;
    }
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date != null) {
      setState(() => _selectedDate = date);
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
    );
    if (time != null) {
      setState(() => _selectedTime = time);
    }
  }

  bool get _canCreate {
    return _selectedDate != null || _selectedTime != null;
  }

  void _saveReminder() {
    final reminder = Reminder(
      id: widget.existingReminder?.id ?? const Uuid().v4(),
      importance: _importance,
      date: _selectedDate,
      time: _selectedTime != null
          ? '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}'
          : null,
      scheduledAt: null,
      isCompleted: widget.existingReminder?.isCompleted ?? false,
      itemId: widget.itemId ?? widget.existingReminder?.itemId,
    );

    if (widget.onSave != null) {
      widget.onSave!(reminder);
      Navigator.pop(context);
    } else {
      // Legacy: return via Navigator.pop for backward compatibility
      Navigator.pop(context, reminder);
    }
  }

  Widget _buildAppearancePreview() {
    if (_selectedDate == null) return const SizedBox.shrink();
    
    final dates = Reminder.getScheduledAppearanceDates(_selectedDate!, _importance);
    final monthFormat = DateFormat('d MMM', 'fr_FR');
    final dateStrings = dates.map((d) => monthFormat.format(d)).join(', ');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "🔮 APPARITIONS PRÉVUES",
            style: TextStyle(color: Colors.white30, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1),
          ),
          const SizedBox(height: 6),
          Text(
            dateStrings,
            style: const TextStyle(color: Colors.white60, fontSize: 12, fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }
}
