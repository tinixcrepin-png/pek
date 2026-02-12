import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import '../services/block_service.dart';
import 'add_appointment_dialog.dart';

class AppointmentTile extends StatefulWidget {
  final Block block;
  final VoidCallback? onTap;

  const AppointmentTile({
    super.key,
    required this.block,
    this.onTap,
  });

  @override
  State<AppointmentTile> createState() => _AppointmentTileState();
}

class _AppointmentTileState extends State<AppointmentTile> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.block.isDeleted) return const SizedBox.shrink();

    // 1. Parse Metadata
    final meta = widget.block.metadata ?? {};
    final DateTime? appointmentDate = meta['appointmentDate'] != null 
        ? DateTime.tryParse(meta['appointmentDate'].toString()) 
        : null;
    final String address = meta['address']?.toString() ?? '';
    final String notes = meta['notes']?.toString() ?? '';
    final String plainTitle = _getPlainText(widget.block.content);

    // 2. Determine State & Color
    final now = DateTime.now();
    bool isUrgent = false; // Today or Overdue
    bool isImminent = false; // Tomorrow
    bool isFuture = true;
    String timeIndicator = "";

    if (appointmentDate != null) {
      final diff = appointmentDate.difference(now);
      if (appointmentDate.year == now.year && appointmentDate.month == now.month && appointmentDate.day == now.day) {
        isUrgent = true;
        isFuture = false;
        timeIndicator = "Aujourd'hui";
      } else if (appointmentDate.isBefore(now)) {
        isUrgent = true;
        isFuture = false;
        timeIndicator = "En retard";
      } else if (diff.inDays < 1) { // Tomorrow (approx)
         isImminent = true;
         isFuture = false;
         timeIndicator = "Demain";
      }
    }

    final Color timeBlockColor = isUrgent 
        ? const Color(0xFFFF7043) // Deep Orange
        : (isImminent ? const Color(0xFFFFCA28) : Colors.grey.shade300); // Amber vs Grey
    
    final Color textColor = isUrgent || isImminent ? Colors.white : Colors.black87;
    final Color dayColor = isUrgent || isImminent ? Colors.white : Colors.black;

    return Dismissible(
      key: Key(widget.block.id),
      direction: DismissDirection.endToStart, // Only swipe LEFT to delete
      confirmDismiss: (direction) async {
        // Delete - show confirmation
        final confirm = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text("Supprimer ce RDV ?"),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Annuler")),
              TextButton(onPressed: () => Navigator.pop(context, true), child: const Text("Supprimer", style: TextStyle(color: Colors.red))),
            ],
          ),
        );
        return confirm ?? false;
      },
      onDismissed: (direction) {
        // Execute the actual deletion AFTER the animation completes
        context.read<BlockService>().deleteBlock(widget.block.id);
      },
      background: Container(
        color: Colors.red.shade400,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(LucideIcons.trash2, color: Colors.white),
      ),
      child: Card(
        margin: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            InkWell(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // LEFT: Time Block
                    Container(
                      width: 70,
                      color: timeBlockColor,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            appointmentDate != null ? DateFormat('dd').format(appointmentDate) : "?",
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: dayColor),
                          ),
                          Text(
                            appointmentDate != null ? DateFormat('MMM', 'fr_FR').format(appointmentDate).toUpperCase() : "",
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: dayColor.withOpacity(0.8)),
                          ),
                        ],
                      ),
                    ),
                    
                    // CENTER: Info
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              plainTitle, 
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            if (appointmentDate != null)
                              Row(
                                children: [
                                  Icon(LucideIcons.clock, size: 14, color: Theme.of(context).hintColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    DateFormat('HH:mm').format(appointmentDate),
                                    style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),

                    // RIGHT: Indicator & Chevron
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (timeIndicator.isNotEmpty)
                             Container(
                               padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                               decoration: BoxDecoration(
                                 color: isUrgent ? Colors.red.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
                                 borderRadius: BorderRadius.circular(8)
                               ),
                               child: Text(
                                 timeIndicator,
                                 style: TextStyle(
                                   fontSize: 10, 
                                   fontWeight: FontWeight.bold,
                                   color: isUrgent ? Colors.red : Colors.orange
                                 ),
                               ),
                             ),
                          const SizedBox(height: 8),
                          Icon(
                            _isExpanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                            color: Theme.of(context).dividerColor,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
            // EXPANSION: Details
            if (_isExpanded)
              Container(
                 color: Theme.of(context).scaffoldBackgroundColor.withOpacity(0.5),
                 padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                 child: Column(
                   crossAxisAlignment: CrossAxisAlignment.stretch,
                   children: [
                     const Divider(),
                     
                     // Address Bar
                     if (address.isNotEmpty)
                       InkWell(
                         onTap: () => _launchMaps(address),
                         borderRadius: BorderRadius.circular(12),
                         child: Container(
                           padding: const EdgeInsets.all(12),
                           decoration: BoxDecoration(
                             color: Colors.blue.withOpacity(0.1), // Nice subtle background
                             borderRadius: BorderRadius.circular(12),
                             border: Border.all(color: Colors.blue.withOpacity(0.2)),
                           ),
                           child: Row(
                             children: [
                               const Icon(LucideIcons.mapPin, color: Colors.blue, size: 20),
                               const SizedBox(width: 12),
                               Expanded(
                                 child: Text(
                                   address,
                                   style: const TextStyle(
                                     color: Colors.blue,
                                     fontWeight: FontWeight.w600,
                                   ),
                                 ),
                               ),
                               const Icon(LucideIcons.externalLink, color: Colors.blue, size: 16),
                             ],
                           ),
                         ),
                       ),
                       
                     if (notes.isNotEmpty) ...[
                       const SizedBox(height: 12),
                       const Text(
                         "Notes",
                         style: TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold),
                       ),
                       const SizedBox(height: 4),
                       Container(
                         padding: const EdgeInsets.all(12),
                         decoration: BoxDecoration(
                           color: Theme.of(context).cardColor,
                           borderRadius: BorderRadius.circular(8),
                           border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.5)),
                         ),
                         child: Text(notes),
                       ),
                     ],

                     const SizedBox(height: 16),
                     
                     // Actions Footer (Edit)
                     Align(
                       alignment: Alignment.centerRight,
                       child: TextButton.icon(
                         onPressed: () => _editAppointment(context, plainTitle, appointmentDate, address, notes),
                         icon: const Icon(LucideIcons.edit3, size: 16),
                         label: const Text("Modifier"),
                       ),
                     ),
                   ],
                 ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _launchMaps(String address) async {
    final query = Uri.encodeComponent(address);
    // Generic geo intent first (best for apps), fallback to web
    final Uri geoUrl = Uri.parse("geo:0,0?q=$query");
    final Uri webUrl = Uri.parse("https://www.google.com/maps/search/?api=1&query=$query");

    try {
      if (await canLaunchUrl(geoUrl)) {
        await launchUrl(geoUrl);
      } else if (await canLaunchUrl(webUrl)) {
        await launchUrl(webUrl);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Impossible d'ouvrir la carte")));
      }
    } catch (e) {
      debugPrint("Map launch error: $e");
    }
  }

  Future<void> _editAppointment(BuildContext context, String title, DateTime? date, String address, String notes) async {
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (context) => AddAppointmentDialog(
          initialData: {
            'title': title,
            'date': date,
            'address': address,
            'notes': notes,
          },
        ),
      );

      if (result != null && mounted) {
        await context.read<BlockService>().updateAppointment(
           widget.block.id,
           title: result['title'],
           date: result['date'],
           address: result['address'],
           notes: result['notes']
        );
        setState(() {}); // Refresh just in case
      }
  }

  String _getPlainText(String content) {
      // Basic fallback since we don't have the context helper here easily 
      if (content.isEmpty) return "Nouveau RDV";
      return content.replaceAll(RegExp(r'[\\[\\]{"insert":}]'), '').replaceAll('\\n', '').trim();
  }
}
