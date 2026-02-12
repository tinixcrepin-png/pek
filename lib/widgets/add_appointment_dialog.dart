import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';

class AddAppointmentDialog extends StatefulWidget {
  final Map<String, dynamic>? initialData; // If null, create mode. If set, edit mode.

  const AddAppointmentDialog({super.key, this.initialData});

  @override
  State<AddAppointmentDialog> createState() => _AddAppointmentDialogState();
}

class _AddAppointmentDialogState extends State<AddAppointmentDialog> {
  late TextEditingController _titleController;
  late TextEditingController _addressController;
  late TextEditingController _notesController;
  late DateTime _selectedDate;
  final FocusNode _titleFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final data = widget.initialData ?? {};
    
    _titleController = TextEditingController(text: data['title'] ?? '');
    _addressController = TextEditingController(text: data['address'] ?? '');
    _notesController = TextEditingController(text: data['notes'] ?? '');
    
    if (data['date'] != null && data['date'] is DateTime) {
       _selectedDate = data['date'];
    } else {
       _selectedDate = DateTime.now().add(const Duration(hours: 1));
    }

    // Focus title immediately if new
    if (widget.initialData == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _titleFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: Theme.of(context).primaryColor,
            ),
          ),
          child: child!,
        );
      },
    );

    if (date != null && mounted) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_selectedDate),
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: ColorScheme.light(
                primary: Theme.of(context).primaryColor,
              ),
            ),
            child: child!,
          );
        },
      );

      if (time != null) {
        setState(() {
          _selectedDate = DateTime(
            date.year,
            date.month,
            date.day,
            time.hour,
            time.minute,
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialData != null;

    return Dialog(
       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
       child: Container(
         padding: const EdgeInsets.all(20),
         constraints: const BoxConstraints(maxWidth: 400),
         child: Column(
           mainAxisSize: MainAxisSize.min,
           crossAxisAlignment: CrossAxisAlignment.stretch,
           children: [
             // Header
             Row(
               children: [
                 Container(
                   padding: const EdgeInsets.all(8),
                   decoration: BoxDecoration(
                     color: isEdit ? Colors.blue.shade100 : Colors.purple.shade100,
                     shape: BoxShape.circle,
                   ),
                   child: Icon(LucideIcons.calendar, color: isEdit ? Colors.blue : Colors.purple, size: 20),
                 ),
                 const SizedBox(width: 12),
                 Text(isEdit ? "Modifier le RDV" : "Nouveau RDV", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
               ],
             ),
             const SizedBox(height: 20),

             // Title Input
             TextField(
               controller: _titleController,
               focusNode: _titleFocus,
               decoration: InputDecoration(
                 labelText: "Titre (ex: Dentiste)",
                 border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                 filled: true,
                 fillColor: Theme.of(context).cardColor,
               ),
               textCapitalization: TextCapitalization.sentences,
             ),
             const SizedBox(height: 12),

             // Date Picker Button
             InkWell(
               onTap: _pickDateTime,
               borderRadius: BorderRadius.circular(12),
               child: Container(
                 padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                 decoration: BoxDecoration(
                   border: Border.all(color: Theme.of(context).dividerColor),
                   borderRadius: BorderRadius.circular(12),
                 ),
                 child: Row(
                   children: [
                     const Icon(LucideIcons.clock, size: 18, color: Colors.grey),
                     const SizedBox(width: 12),
                     Text(
                       DateFormat('EEE d MMM à HH:mm', 'fr_FR').format(_selectedDate),
                       style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                     ),
                     const Spacer(),
                     const Icon(LucideIcons.chevronDown, size: 16, color: Colors.grey),
                   ],
                 ),
               ),
             ),
             const SizedBox(height: 12),

             // Address (Optional)
             TextField(
               controller: _addressController,
               decoration: InputDecoration(
                 labelText: "Adresse (Optionnel)",
                 prefixIcon: const Icon(LucideIcons.mapPin, size: 18),
                 border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
               ),
             ),
             const SizedBox(height: 12),
             
             // Notes (Optional)
             TextField(
               controller: _notesController,
               decoration: InputDecoration(
                 labelText: "Notes (Optionnel)",
                 prefixIcon: const Icon(LucideIcons.fileText, size: 18),
                 border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
               ),
               maxLines: 2,
             ),

             const SizedBox(height: 24),

             // Actions
             Row(
               mainAxisAlignment: MainAxisAlignment.end,
               children: [
                 TextButton(
                   onPressed: () => Navigator.pop(context),
                   child: const Text("Annuler"),
                 ),
                 const SizedBox(width: 8),
                 ElevatedButton(
                   onPressed: () {
                     if (_titleController.text.trim().isEmpty) return;
                     
                     Navigator.pop(context, {
                       'title': _titleController.text.trim(),
                       'date': _selectedDate,
                       'address': _addressController.text.trim(),
                       'notes': _notesController.text.trim(),
                     });
                   },
                   style: ElevatedButton.styleFrom(
                     backgroundColor: isEdit ? Colors.blue : Colors.purple,
                     foregroundColor: Colors.white,
                     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                     padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                   ),
                   child: Text(isEdit ? "Enregistrer" : "Ajouter"),
                 ),
               ],
             ),
           ],
         ),
       ),
    );
  }
}
