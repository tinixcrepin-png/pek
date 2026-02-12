import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:uuid/uuid.dart';
import '../../models/reminder_model.dart';

class ReminderConfigSheet extends StatefulWidget {
  final Reminder? existingReminder;

  const ReminderConfigSheet({
    super.key,
    this.existingReminder,
  });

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
              // Header
              Row(
                children: [
                  const Icon(LucideIcons.bell, size: 24),
                  const SizedBox(width: 12),
                  Text(
                    widget.existingReminder == null ? 'Nouveau rappel' : 'Modifier le rappel',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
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
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              if (_selectedDate != null)
                TextButton.icon(
                  onPressed: () => setState(() => _selectedDate = null),
                  icon: const Icon(LucideIcons.x, size: 16),
                  label: const Text('Retirer la date'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.grey,
                  ),
                ),
              const SizedBox(height: 16),

              // Time selection
              const Text(
                'Heure (optionnel)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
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
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _canCreate ? _createReminder : null,
                      child: Text(widget.existingReminder == null ? 'Créer' : 'Modifier'),
                    ),
                  ),
                ],
              ),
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
          color: isSelected ? _getImportanceColor(importance).withOpacity(0.15) : null,
          border: Border.all(
            color: isSelected ? _getImportanceColor(importance) : Colors.grey.withOpacity(0.3),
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
                color: isSelected ? _getImportanceColor(importance) : null,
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
    // At least date OR time must be set
    return _selectedDate != null || _selectedTime != null;
  }

  void _createReminder() {
    final reminder = Reminder(
      id: widget.existingReminder?.id ?? const Uuid().v4(),
      importance: _importance,
      date: _selectedDate,
      time: _selectedTime != null
          ? '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}'
          : null,
      scheduledAt: null, // Will be calculated by service
      isCompleted: widget.existingReminder?.isCompleted ?? false,
    );

    Navigator.pop(context, reminder);
  }
}
