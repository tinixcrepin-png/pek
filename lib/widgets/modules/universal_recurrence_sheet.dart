import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../models/block_model.dart';
import '../../services/block_service.dart';

class UniversalRecurrenceSheet extends StatefulWidget {
  final Block block;
  final Color accentColor;

  const UniversalRecurrenceSheet({
    super.key,
    required this.block,
    required this.accentColor,
  });

  /// Convenience method to show the sheet as a modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required Block block,
    required Color accentColor,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => UniversalRecurrenceSheet(
        block: block,
        accentColor: accentColor,
      ),
    );
  }

  @override
  State<UniversalRecurrenceSheet> createState() => _UniversalRecurrenceSheetState();
}

class _UniversalRecurrenceSheetState extends State<UniversalRecurrenceSheet> {
  // null means "Aucune"
  RecurrenceType? _selectedType;
  int _intervalValue = 1;
  final Set<int> _selectedDays = {};

  static const List<String> _dayLabels = [
    'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim',
  ];

  @override
  void initState() {
    super.initState();
    // Parse from metadata
    if (widget.block.metadata != null && widget.block.metadata!['recurrence'] != null) {
      final rec = widget.block.metadata!['recurrence'] as Map;
      final unit = rec['unit'] as String?;
      final freq = (rec['frequency'] as num?)?.toInt() ?? 1;
      
      if (unit == 'days') {
        if (freq == 1) {
          _selectedType = RecurrenceType.daily;
        } else {
          _selectedType = RecurrenceType.interval;
          _intervalValue = freq;
        }
      } else if (unit == 'weeks') {
        _selectedType = RecurrenceType.weekly;
        if (rec['weekDays'] != null) {
           _selectedDays.addAll((rec['weekDays'] as List).cast<int>());
        }
      } else if (unit == 'months') {
        _selectedType = RecurrenceType.monthly;
      }
    }
  }

  bool get _canSave {
    if (_selectedType == RecurrenceType.weekly && _selectedDays.isEmpty) {
      return false;
    }
    return true;
  }

  Future<void> _onConfirm() async {
    final blockService = Provider.of<BlockService>(context, listen: false);
    
    if (_selectedType == null) {
      await blockService.removeBlockRecurrence(widget.block.id);
    } else {
      String unit = 'days';
      int freq = 1;
      List<int>? weekDays;

      switch (_selectedType!) {
        case RecurrenceType.daily:
          unit = 'days';
          freq = 1;
          break;
        case RecurrenceType.interval:
          unit = 'days';
          freq = _intervalValue;
          break;
        case RecurrenceType.weekly:
          unit = 'weeks';
          freq = 1;
          weekDays = _selectedDays.toList()..sort();
          break;
        case RecurrenceType.monthly:
          unit = 'months';
          freq = 1;
          break;
      }

      await blockService.setBlockRecurrence(
        widget.block.id,
        frequency: freq,
        unit: unit,
        weekDays: weekDays,
      );
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BlockService>(
      builder: (context, _, __) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Title
                  Row(
                    children: [
                      Icon(LucideIcons.repeat, color: widget.accentColor, size: 18),
                      const SizedBox(width: 8),
                      const Text(
                        'Tâche Récurrente',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // Choice chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip(null, 'Aucune'),
                      _buildChip(RecurrenceType.daily, 'Quotidien'),
                      _buildChip(RecurrenceType.interval, 'Tous les X jours'),
                      _buildChip(RecurrenceType.weekly, 'Hebdomadaire'),
                      _buildChip(RecurrenceType.monthly, 'Mensuel'),
                    ],
                  ),
                  // Interval row
                  if (_selectedType == RecurrenceType.interval) ...[
                    const SizedBox(height: 20),
                    _buildIntervalRow(),
                  ],
                  // Weekly day selector
                  if (_selectedType == RecurrenceType.weekly) ...[
                    const SizedBox(height: 20),
                    _buildWeeklySelector(),
                  ],
                  const SizedBox(height: 28),
                  // Save button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _canSave ? _onConfirm : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: widget.accentColor,
                        disabledBackgroundColor: Colors.white12,
                        foregroundColor: Colors.black,
                        disabledForegroundColor: Colors.white38,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Enregistrer',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildChip(RecurrenceType? type, String label) {
    final isSelected = _selectedType == type;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedType = type),
      selectedColor: widget.accentColor.withOpacity(0.25),
      backgroundColor: Colors.white10,
      labelStyle: TextStyle(
        color: isSelected ? widget.accentColor : Colors.white70,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
      ),
      side: BorderSide(
        color: isSelected ? widget.accentColor : Colors.transparent,
        width: 1.5,
      ),
      showCheckmark: false,
    );
  }

  Widget _buildIntervalRow() {
    return Row(
      children: [
        const Text(
          'Tous les',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        const SizedBox(width: 12),
        _buildCounterButton(
          icon: LucideIcons.minus,
          onPressed: _intervalValue > 1
              ? () => setState(() => _intervalValue--)
              : null,
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 36,
          child: Text(
            '$_intervalValue',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 12),
        _buildCounterButton(
          icon: LucideIcons.plus,
          onPressed: _intervalValue < 30
              ? () => setState(() => _intervalValue++)
              : null,
        ),
        const SizedBox(width: 12),
        const Text(
          'jours',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildCounterButton({
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 20, color: onPressed == null ? Colors.white24 : Colors.white),
        style: IconButton.styleFrom(
          backgroundColor: Colors.white10,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Widget _buildWeeklySelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Répéter chaque :',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(7, (index) {
            final dayIndex = index + 1; // 1 = Monday, 7 = Sunday
            final isSelected = _selectedDays.contains(dayIndex);
            return FilterChip(
              label: Text(_dayLabels[index]),
              selected: isSelected,
              onSelected: (selected) {
                setState(() {
                  if (selected) {
                    _selectedDays.add(dayIndex);
                  } else {
                    _selectedDays.remove(dayIndex);
                  }
                });
              },
              selectedColor: widget.accentColor.withOpacity(0.25),
              backgroundColor: Colors.white10,
              labelStyle: TextStyle(
                color: isSelected ? widget.accentColor : Colors.white70,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
              side: BorderSide(
                color: isSelected ? widget.accentColor : Colors.transparent,
                width: 1.5,
              ),
              showCheckmark: false,
            );
          }),
        ),
      ],
    );
  }
}
