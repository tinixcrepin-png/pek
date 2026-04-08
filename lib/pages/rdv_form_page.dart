import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';

class RdvFormPage extends StatefulWidget {
  final Block? existingRdv;

  const RdvFormPage({super.key, this.existingRdv});

  @override
  State<RdvFormPage> createState() => _RdvFormPageState();
}

class _RdvFormPageState extends State<RdvFormPage> {
  late TextEditingController _titleController;
  late TextEditingController _addressController;
  late TextEditingController _notesController;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final blockService = context.read<BlockService>();
    final data = widget.existingRdv?.metadata ?? {};
    
    _titleController = TextEditingController(text: widget.existingRdv != null ? blockService.cleanText(widget.existingRdv!.content) : '');
    _addressController = TextEditingController(text: data['address'] ?? '');
    _notesController = TextEditingController(text: data['notes'] ?? '');
    
    if (data['appointmentDate'] != null) {
       _selectedDate = DateTime.tryParse(data['appointmentDate']) ?? DateTime.now().add(const Duration(hours: 1));
    } else {
       _selectedDate = DateTime.now().add(const Duration(hours: 1));
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );

    if (date != null && mounted) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_selectedDate),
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

  void _save() {
    if (_titleController.text.trim().isEmpty) return;
    
    final blockService = context.read<BlockService>();
    if (widget.existingRdv != null) {
       blockService.updateAppointment(
         widget.existingRdv!.id,
         title: _titleController.text.trim(),
         date: _selectedDate,
         address: _addressController.text.trim(),
         notes: _notesController.text.trim(),
       );
    } else {
       // Logic for new RDV if needed, but the router uses existing ones.
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const accentColor = Color(0xFFE040FB); // Purple matching Agenda

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, color: Colors.white54),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.existingRdv != null ? "Modifier le RDV" : "Nouveau RDV",
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text("ENREGISTRER", style: TextStyle(color: accentColor, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon Header
            Center(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                  border: Border.all(color: accentColor.withOpacity(0.2)),
                ),
                child: const Icon(LucideIcons.calendar, color: accentColor, size: 40),
              ),
            ),
            const SizedBox(height: 40),

            // Title
            const Text("TITRE", style: TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 2)),
            TextField(
              controller: _titleController,
              autofocus: widget.existingRdv == null,
              style: const TextStyle(color: Colors.white, fontSize: 18),
              decoration: const InputDecoration(
                hintText: "Détails du rendez-vous...",
                hintStyle: TextStyle(color: Colors.white24),
                border: InputBorder.none,
              ),
            ),
            const Divider(color: Colors.white12, height: 32),

            // Date & Time
            const Text("DATE ET HEURE", style: TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 2)),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDateTime,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    const Icon(LucideIcons.clock, color: accentColor, size: 20),
                    const SizedBox(width: 16),
                    Text(
                      DateFormat('EEEE d MMMM à HH:mm', 'fr_FR').format(_selectedDate),
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(color: Colors.white12, height: 32),

            // Location
            const Text("LIEU", style: TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 2)),
            TextField(
              controller: _addressController,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              decoration: const InputDecoration(
                hintText: "Lieu ou adresse...",
                hintStyle: TextStyle(color: Colors.white24),
                border: InputBorder.none,
                prefixIcon: Icon(LucideIcons.mapPin, color: Colors.white24, size: 18),
                prefixIconConstraints: BoxConstraints(minWidth: 36),
              ),
            ),
            const Divider(color: Colors.white12, height: 32),

            // Notes
            const Text("NOTES", style: TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 2)),
            TextField(
              controller: _notesController,
              maxLines: null,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              decoration: const InputDecoration(
                hintText: "Notes complémentaires...",
                hintStyle: TextStyle(color: Colors.white24),
                border: InputBorder.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
