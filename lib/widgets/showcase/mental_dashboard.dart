import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Haptic
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/block_service.dart';
import '../../models/block_model.dart';
import '../../models/reminder_model.dart';
import '../../pages/block_page.dart';
import 'showcase_widgets.dart';
import 'focus_immersion.dart';

class MentalDashboard extends StatefulWidget {
  const MentalDashboard({super.key});

  @override
  State<MentalDashboard> createState() => _MentalDashboardState();
}

class _MentalDashboardState extends State<MentalDashboard> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
       children: [
          Expanded(
             child: PageView(
                controller: _pageController,
                onPageChanged: (index) {
                   setState(() => _currentPage = index);
                   HapticFeedback.selectionClick();
                },
                children: const [
                   // PAGE 1: TIMELINE (L'Essentiel)
                   _TimelinePage(),
                   
                   // PAGE 2: BENTO GRID (Action)
                   _GridPage(),
                ],
             ),
          ),
          
          // Page Indicator
          Padding(
             padding: const EdgeInsets.only(bottom: 8.0),
             child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(2, (index) => AnimatedContainer(
                   duration: const Duration(milliseconds: 300),
                   margin: const EdgeInsets.symmetric(horizontal: 4),
                   width: _currentPage == index ? 24 : 8,
                   height: 8,
                   decoration: BoxDecoration(
                      color: _currentPage == index ? Colors.cyanAccent : Colors.white12,
                      borderRadius: BorderRadius.circular(4),
                   ),
                )),
             ),
          ),
       ],
    );
  }
}

class _TimelinePage extends StatefulWidget {
  const _TimelinePage();

  @override
  State<_TimelinePage> createState() => _TimelinePageState();
}

class _TimelinePageState extends State<_TimelinePage> with SingleTickerProviderStateMixin {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0), // Global Padding
        child: Column(
          children: [
            // Spacer
            const SizedBox(height: 60),

            // 1. WEEK RIBBON (Days Capsule + Time)
            const Center(child: WeekRibbon()), 
            
            const SizedBox(height: 20),

            // 2. SCROLLABLE CONTENT (Finance Alerts + Appointments + Focus)
            Expanded(
               child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                     // FINANCE ALERTS (Sticky Top)
                     _buildFinanceAlerts(context),
                     
                     // REMINDER ALERTS (Global Collector)
                     _buildReminderAlerts(context),
                     
                     const SizedBox(height: 12),
                     
                     // TODAY'S APPOINTMENTS
                     _buildTodayAppts(context),
                     
                     const SizedBox(height: 12),
                     
                     // DAILY FOCUS LIST
                     _buildDailyFocusList(context),
                  ],
               ),
            ),

            // 3. MODULE RACK (Bottom Toggle)
            const Padding(
              padding: EdgeInsets.only(bottom: 24.0),
              child: ModuleRack(), 
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinanceAlerts(BuildContext context) {
     final blockService = context.watch<BlockService>();
     final allBlocks = blockService.getAllBlocks();
     final now = DateTime.now();
     final today = DateTime(now.year, now.month, now.day);
     final List<Widget> alerts = [];

     // STEP 1: Find Finance Parent Blocks DIRECTLY (bypass getStrictModules)
     final financeParents = allBlocks.where((b) =>
        !b.isDeleted && 
        (b.layoutMode == 'debt_list' || b.layoutMode == 'creditor_list')
     ).toList();

     print('[FINANCE_ALERT] === START === allBlocks: ${allBlocks.length}, financeParents: ${financeParents.length}');
     for (var fp in financeParents) {
        print('[FINANCE_ALERT] Parent: layout=${fp.layoutMode}, active=${fp.isShowcaseActive}, children=${fp.childrenIds.length}');
     }

     for (var parent in financeParents) {
        // Respect showcase active
        if (!parent.isShowcaseActive) {
           print('[FINANCE_ALERT] SKIPPED (not active): ${parent.layoutMode}');
           continue;
        }

        final isDebt = parent.layoutMode == 'debt_list';
        final isCredit = parent.layoutMode == 'creditor_list';

        // STEP 2: Iterate Children (Person Blocks)
        for (final childId in parent.childrenIds) {
           final child = allBlocks.where((b) => b.id == childId && !b.isDeleted).toList();
           if (child.isEmpty) { 
              print('[FINANCE_ALERT] Child $childId NOT FOUND or DELETED');
              continue; 
           }
           final person = child.first;
           final meta = person.metadata ?? {};
           final personName = _getDisplayName(person);
           final phone = meta['phone'] as String?;

           // STEP 3: Read Transactions
           final transactions = meta['transactions'];
           print('[FINANCE_ALERT] Person: $personName, txType=${transactions.runtimeType}, txCount=${transactions is List ? transactions.length : 0}');

           if (transactions is! List) {
              print('[FINANCE_ALERT]   ⚠️ transactions is NOT a List, skipping');
              continue;
           }

           for (var tx in transactions) {
              if (tx is! Map) continue;
              if (tx['isPaid'] == true) continue;

              final amount = ((tx['amount'] ?? 0) as num).toDouble();
              final dateStr = tx['date']?.toString();
              
              print('[FINANCE_ALERT]   TX: amount=$amount, date=$dateStr, isPaid=${tx['isPaid']}');

              if (dateStr == null) continue;
              final date = DateTime.tryParse(dateStr);
              if (date == null) { print('[FINANCE_ALERT]     ❌ Could not parse date: $dateStr'); continue; }

              final echeance = DateTime(date.year, date.month, date.day);

              // STEP 4: Compare Dates (Explicit Year/Month/Day)
              final isToday = echeance.year == today.year && 
                              echeance.month == today.month && 
                              echeance.day == today.day;
              final isLate = echeance.isBefore(today);
              final daysUntil = echeance.difference(today).inDays;

              print('[FINANCE_ALERT]     echeance=$echeance, today=$today, isToday=$isToday, isLate=$isLate, daysUntil=$daysUntil');

              // DEBT: Show if within 3 days OR late (unpaid)
              if (isDebt && daysUntil <= 3) {
                 String labelTemps;
                 if (isLate) { labelTemps = 'RETARD ${daysUntil.abs()}j'; }
                 else if (isToday) { labelTemps = "AUJOURD'HUI"; }
                 else if (daysUntil == 1) { labelTemps = 'DEMAIN'; }
                 else { labelTemps = 'Dans ${daysUntil}j'; }
                 final label = "Payer $personName (${amount.toStringAsFixed(0)}\$) — $labelTemps";
                 print('[FINANCE_ALERT]     ✅ ADDING DEBT ALERT: $label');
                 alerts.insert(0, _buildFinanceAlertTile(
                    color: Colors.pinkAccent,
                    icon: Icons.warning_amber_rounded,
                    title: "ÉCHÉANCE DETTE",
                    subtitle: label,
                    isLate: isLate,
                    onTap: () => _launchCall(context, phone),
                 ));
              }

              // CREDIT: Show if within 3 days (J-3 to J-0) or late
              if (isCredit && (daysUntil >= 0 && daysUntil <= 3 || isLate)) {
                 String labelTemps;
                 if (isLate) { labelTemps = 'RETARD ${daysUntil.abs()}j'; }
                 else if (isToday) { labelTemps = "AUJOURD'HUI"; }
                 else if (daysUntil == 1) { labelTemps = 'DEMAIN'; }
                 else { labelTemps = 'Dans ${daysUntil}j'; }
                 final label = "Relancer $personName (${amount.toStringAsFixed(0)}\$) — $labelTemps";
                 print('[FINANCE_ALERT]     ✅ ADDING CREDIT ALERT: $label');
                 alerts.add(_buildFinanceAlertTile(
                    color: Colors.tealAccent,
                    icon: Icons.monetization_on_outlined,
                    title: "RAPPEL CRÉANCE",
                    subtitle: label,
                    isLate: isLate,
                    onTap: () => _launchCall(context, phone),
                 ));
              }
           }
        }
     }

     print('[FINANCE_ALERT] === END === total alerts: ${alerts.length}');
     if (alerts.isEmpty) return const SizedBox.shrink();
     return Column(children: alerts);
  }

  Widget _buildReminderAlerts(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final agenda = blockService.getGlobalAgenda();
    final allBlocks = blockService.getAllBlocks();
    
    final alerts = <Widget>[];

    // Filter for REMINDER ALERTS only (those with isAlert flag)
    final reminderAlerts = agenda.where((e) => e.metadata != null && e.metadata!['isAlert'] == true).toList();

    for (final event in reminderAlerts) {
      final block = allBlocks.firstWhere((b) => b.id == event.blockId, orElse: () => event.originalObject as Block);
      final reminders = blockService.parseReminders(block);
      final reminderId = event.metadata!['reminderId'];
      final reminder = reminders.firstWhere((r) => r.id == reminderId, orElse: () => reminders.first);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final targetDay = DateTime(reminder.date!.year, reminder.date!.month, reminder.date!.day);
      final diff = targetDay.difference(today).inDays;

      String label;
      if (diff < 0) {
        label = 'RETARD ${-diff}j';
      } else if (diff == 0) {
        label = "AUJOURD'HUI";
      } else if (diff == 1) {
        label = "DEMAIN";
      } else {
        label = 'DANS ${diff}j';
      }

      final color = diff < 0 
          ? Colors.red 
          : (reminder.importance == ReminderImportance.urgent 
              ? Colors.orangeAccent 
              : Colors.blueAccent);

      alerts.add(
        _buildReminderAlertTile(
          context: context,
          blockId: block.id,
          reminder: reminder,
          color: color,
          title: event.title,
          label: label,
          isLate: diff < 0,
        ),
      );
    }

    if (alerts.isEmpty) return const SizedBox.shrink();
    return Column(children: alerts);
  }

  /// Alert tile for reminders with 3 actions: Open Source, Dismiss (Terminer), Delete
  Widget _buildReminderAlertTile({
    required BuildContext context,
    required String blockId,
    required Reminder reminder,
    required Color color,
    required String title,
    required String label,
    bool isLate = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 4)),
        color: color.withOpacity(0.05),
      ),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: blockId)));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(LucideIcons.bell, color: color, size: 14),
              const SizedBox(width: 12),
              // Flexible Title
              Expanded(
                child: Text(
                  '${reminder.importance.icon} $title',
                  style: TextStyle(
                    color: isLate ? Colors.redAccent : Colors.white.withOpacity(0.9),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              // Fixed width label to ensure visibility
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(LucideIcons.moreVertical, size: 16, color: Colors.white24),
                onPressed: () => _showReminderOptionsMenu(context, blockId, reminder, color, title),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReminderOptionsMenu(BuildContext context, String blockId, Reminder reminder, Color color, String title) {
    final blockService = context.read<BlockService>();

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
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text(
                title,
                style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold),
                maxLines: 1, overflow: TextOverflow.ellipsis,
              ),
            ),
            const Divider(color: Colors.white12),
            // Open Source
            ListTile(
              leading: const Icon(LucideIcons.externalLink, color: Colors.white54),
              title: const Text('Aller à la source', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheetCtx);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: blockId)));
              },
            ),
            // Snooze (Hide for today)
            ListTile(
              leading: const Icon(LucideIcons.eyeOff, color: Colors.amberAccent),
              title: const Text('Masquer pour aujourd\'hui', style: TextStyle(color: Colors.white)),
              onTap: () {
                blockService.dismissReminder(blockId, reminder.id);
                Navigator.pop(sheetCtx);
              },
            ),
            // Delete with confirmation
            ListTile(
              leading: const Icon(LucideIcons.trash2, color: Colors.redAccent),
              title: const Text('Supprimer le rappel', style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showDeleteConfirmation(context, blockId, reminder.id);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteConfirmation(BuildContext context, String blockId, String reminderId) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Supprimer ce rappel ?', style: TextStyle(color: Colors.white, fontSize: 16)),
        content: const Text(
          'Cette action est irréversible et annulera complètement le rappel.',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Annuler', style: TextStyle(color: Colors.grey)),
          ),
          FilledButton(
            onPressed: () {
              context.read<BlockService>().removeReminder(blockId, reminderId);
              Navigator.pop(dialogCtx);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  Widget _buildFinanceAlertTile({
     required Color color,
     required IconData icon,
     required String title,
     required String subtitle,
     required VoidCallback onTap,
     bool isLate = false,
  }) {
     return GestureDetector(
        onTap: () {
           HapticFeedback.mediumImpact();
           onTap();
        },
        child: Container(
           margin: const EdgeInsets.only(bottom: 12),
           padding: const EdgeInsets.all(12),
           decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              border: Border(left: BorderSide(color: color, width: 4)),
              borderRadius: BorderRadius.circular(8),
           ),
           child: Row(
              children: [
                 Icon(icon, color: color, size: 20),
                 const SizedBox(width: 10),
                 Expanded(
                    child: Column(
                       crossAxisAlignment: CrossAxisAlignment.start,
                       children: [
                          Text(
                             title,
                             style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                          const SizedBox(height: 2),
                          Text(
                             subtitle,
                             style: TextStyle(
                                color: isLate ? Colors.redAccent : Colors.white, 
                                fontSize: 14,
                                fontWeight: isLate ? FontWeight.bold : FontWeight.normal,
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

  Widget _buildAlertItem({
    required BuildContext context,
    required Color color,
    required IconData icon,
    required String text,
    required VoidCallback onTap,
    bool isLate = false,
  }) {
      return GestureDetector(
         onTap: () {
            HapticFeedback.mediumImpact();
            onTap();
         },
         child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
               border: Border(left: BorderSide(color: color, width: 4)),
               color: color.withOpacity(0.05),
            ),
            child: Row(
               children: [
                  Icon(icon, color: color, size: 16),
                  const SizedBox(width: 12),
                  Expanded(
                     child: Text(
                        text,
                        style: TextStyle(
                           color: isLate ? Colors.redAccent : Colors.white,
                           fontWeight: FontWeight.w600,
                           fontSize: 14,
                        ),
                     ),
                  ),
                  if (!isLate)
                    Icon(LucideIcons.chevronRight, color: Colors.white24, size: 16),
               ],
            ),
         ),
      );
  }

  String _getDisplayName(Block block) {
    try {
      // Simple parse attempt if content is JSON
      if (block.content.startsWith('[')) {
          return block.content.replaceAll(RegExp(r'\[?\{"insert":"'), '').replaceAll(RegExp(r'\\n"?\}?\]?'), '').trim();
      }
      return block.content.trim();
    } catch (_) {
      return block.content.trim();
    }
  }

  Future<void> _launchCall(BuildContext context, String? phone) async {
     if (phone == null || phone.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
           content: Text("Aucun numéro de téléphone enregistré."),
           duration: Duration(seconds: 2),
        ));
        return;
     }
     final uri = Uri(scheme: 'tel', path: phone);
     if (await canLaunchUrl(uri)) { // Requires package:url_launcher
        await launchUrl(uri); 
     }
  }

  Widget _buildTodayAppts(BuildContext context) {
     final blockService = context.watch<BlockService>();
     final modules = blockService.getStrictModules();
     final allBlocks = blockService.getAllBlocks();
     final todayEvents = <Map<String, dynamic>>[];

     final now = DateTime.now();

     for (var module in modules) {
        // STRICT FILTER: Only show if module is active in Rack
        if (!module.isShowcaseActive) continue;
        // Only RDV modules (appointment_list layout)
        if (module.layoutMode != 'appointment_list') continue;

        // READ REAL DATA: Child Blocks with appointmentDate
        for (final childId in module.childrenIds) {
           Block? child;
           try { child = allBlocks.firstWhere((b) => b.id == childId); } catch (_) { continue; }
           if (child.isDeleted) continue;
           
           final meta = child.metadata;
           if (meta != null && meta['appointmentDate'] != null) {
              final date = DateTime.tryParse(meta['appointmentDate'].toString());
              if (date != null && date.year == now.year && date.month == now.month && date.day == now.day) {
                 // Extract clean title
                 String title = child.content;
                 if (title.startsWith('[')) {
                    try {
                       title = title.replaceAll(RegExp(r'\[?\{"insert":"'), '').replaceAll(RegExp(r'\\n"?\}?\]?'), '').trim();
                    } catch (_) {}
                 }
                 todayEvents.add({
                    'time': DateFormat('HH:mm').format(date),
                    'title': title,
                    'date': date,
                 });
              }
           }
        }
     }

     if (todayEvents.isEmpty) return const SizedBox.shrink();

     // Sort by time
     todayEvents.sort((a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime));

     return Container(
        margin: const EdgeInsets.only(bottom: 20),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        child: Column(
           children: todayEvents.map((e) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                 border: Border(left: BorderSide(color: Colors.purpleAccent, width: 4)),
                 // color: Colors.purpleAccent.withOpacity(0.05), // Optional fill
              ),
              child: Row(
                 children: [
                    Text(
                       e['time'],
                       style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                       child: Text(
                          e['title'],
                          style: const TextStyle(color: Colors.white, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                       ),
                    ),
                 ],
              ),
           )).toList(),
        ),
     );
  }

  String _formatRecurrenceLabel(Map rec) {
    if (rec['unit'] == 'days') {
       final f = rec['frequency'] ?? 1;
       if (f == 1) return 'Quotidien';
       return 'J+$f';
    } else if (rec['unit'] == 'weeks') {
       return 'Hebdo';
    } else if (rec['unit'] == 'months') {
       return 'Mensuel';
    }
    return '';
  }

  Widget _buildDailyFocusList(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final allBlocks = blockService.getAllBlocks();
    final allModules = blockService.getStrictModules();
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    // ── Helpers ───────────────────────────────────────────────────────────────
    bool isItemDueToday(item) {
      if (item.nextOccurrence != null && item.nextOccurrence!.isAfter(todayEnd)) return false;
      if (item.nextOccurrence != null) return true; // today or overdue
      if (item.isDaily == true || item.recurrenceType == RecurrenceType.daily) return true;
      if (item.recurrenceType == null) return true;
      if (item.recurrenceType == RecurrenceType.weekly) {
        final days = (item.weekDays as List<int>?) ?? [];
        if (days.isEmpty) return true;
        return days.contains(now.weekday);
      }
      return true; // interval / monthly: always show on first run
    }

    bool isBlockDueToday(Map rec) {
      final nextDueDateStr = rec['nextDueDate'] as String?;
      if (nextDueDateStr == null) {
        final unit = (rec['unit'] as String?) ?? 'days';
        if (unit == 'weeks') {
          final rawDays = rec['weekDays'];
          if (rawDays != null) {
            final days = (rawDays as List).map((e) => e as int).toList();
            if (days.isNotEmpty) return days.contains(now.weekday);
          }
        }
        return true;
      }
      final nextDue = DateTime.tryParse(nextDueDateStr);
      if (nextDue == null) return true;
      return !nextDue.isAfter(todayEnd);
    }

    bool isOverdue(DateTime? nextOcc) => nextOcc != null && nextOcc.isBefore(todayStart);

    bool isBlockOverdue(Map rec) {
      final s = rec['nextDueDate'] as String?;
      if (s == null) return false;
      final d = DateTime.tryParse(s);
      return d != null && d.isBefore(todayStart);
    }

    // ── Collect items ─────────────────────────────────────────────────────────
    final displayItems = <Map<String, dynamic>>[];
    String? targetBlockId;

    // 1. Module checklist items
    for (final module in allModules) {
      if (module.checklist == null || module.checklist!.isEmpty) continue;
      for (final item in module.checklist!) {
        if (!(item.isDaily || item.recurrenceType != null)) continue;
        if (item.isChecked) continue;
        if (!isItemDueToday(item)) continue;
        displayItems.add({
          'text': item.text,
          'isGlobal': false,
          'blockId': module.id,
          'itemId': item.id,
          'isDaily': item.isDaily,
          'isOverdue': isOverdue(item.nextOccurrence),
          'rec': null,
        });
        targetBlockId ??= module.id;
      }
    }

    // 2. Global recurring blocks
    for (final b in allBlocks) {
      if (b.isDeleted || b.isCompleted) continue;
      if (b.metadata == null || b.metadata!['recurrence'] == null) continue;
      final rec = b.metadata!['recurrence'] as Map;
      if (!isBlockDueToday(rec)) continue;
      final isDailyBlock = rec['unit'] == 'days' && (rec['frequency'] == 1 || rec['frequency'] == null);
      String text = b.content;
      if (text.startsWith('[')) {
        try { text = text.replaceAll(RegExp(r'\[?\{"insert":"'), '').replaceAll(RegExp(r'\\n"?\}?\]?'), '').trim(); } catch (_) {}
      }
      displayItems.add({
        'text': text,
        'isGlobal': true,
        'blockId': b.id,
        'isDaily': isDailyBlock,
        'isOverdue': isBlockOverdue(rec),
        'rec': rec,
      });
    }

    // ── Empty state ───────────────────────────────────────────────────────────
    if (displayItems.isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: Text(
          "Rien à faire aujourd'hui ✓",
          style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.3), fontStyle: FontStyle.italic),
        ),
      );
    }

    // ── Sort: overdue first, then daily ───────────────────────────────────────
    displayItems.sort((a, b) {
      final oA = a['isOverdue'] == true ? 0 : 1;
      final oB = b['isOverdue'] == true ? 0 : 1;
      if (oA != oB) return oA.compareTo(oB);
      final dA = a['isDaily'] == true ? 0 : 1;
      final dB = b['isDaily'] == true ? 0 : 1;
      return dA.compareTo(dB);
    });

    const int previewCount = 3;
    final previewItems = displayItems.take(previewCount).toList();
    final overflowCount = displayItems.length - previewCount;

    const Color accentGreen = Color(0xFF00E676);
    const Color accentOrange = Color(0xFFFF9800);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 6, height: 6, decoration: const BoxDecoration(color: accentGreen, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              const Text("TÂCHES DU JOUR", style: TextStyle(color: accentGreen, fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.bold)),
            ],
          ),
        ),

        // Items
        ...previewItems.map((meta) {
          final isGlobal = meta['isGlobal'] as bool;
          final text = meta['text'] as String;
          final isDaily = meta['isDaily'] as bool;
          final overdue = meta['isOverdue'] as bool? ?? false;
          final rec = meta['rec'] as Map?;
          final dotColor = overdue ? accentOrange : accentGreen;

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.mediumImpact();
                if (isGlobal) {
                  context.read<BlockService>().completeRecurringBlock(meta['blockId']);
                } else {
                  context.read<BlockService>().toggleChecklistItem(meta['blockId'], meta['itemId']);
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 16, height: 16,
                    decoration: BoxDecoration(
                      color: dotColor.withOpacity(0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: dotColor, width: 2),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          text,
                          style: TextStyle(color: overdue ? accentOrange : Colors.white, fontSize: 18, fontWeight: FontWeight.w400),
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (overdue)
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Text("En retard", style: TextStyle(color: accentOrange, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                          )
                        else if (!isDaily && rec != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(_formatRecurrenceLabel(rec), style: TextStyle(color: accentGreen.withOpacity(0.6), fontSize: 10)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),

        // "See more" button
        if (overflowCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                final dest = targetBlockId ?? (allModules.isNotEmpty ? allModules.first.id : "root");
                Navigator.push(context, MaterialPageRoute(builder: (_) => FocusImmersionPage(blockId: dest)));
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("Voir tout ($overflowCount de plus)", style: const TextStyle(color: accentGreen, fontSize: 13, fontStyle: FontStyle.italic)),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_forward, color: accentGreen, size: 14),
                ],
              ),
            ),
          ),
      ],
    );
  }
}


class _GridPage extends StatelessWidget {
   const _GridPage();

   @override
   Widget build(BuildContext context) {
      final blockService = context.watch<BlockService>();
      final allMods = blockService.getStrictModules();
      final rawModules = allMods.where((b) => b.isShowcaseActive).toList();

      // DEBUG
      debugPrint('[GridPage] getStrictModules: ${allMods.length}, active: ${rawModules.length}');
      for (final b in allMods) {
        debugPrint('[GridPage]  block: id=${b.id.substring(0,8)}, layout=${b.layoutMode}, active=${b.isShowcaseActive}, parent=${b.parentId}');
      }

      // Extract plain text title from Quill JSON content
      String plainTitle(Block b) => BlockService.getPlainText(b.content).toLowerCase().trim();

      // Filter out blocks that are literally named "tâches" (raw task block, not the module)
      final modules = rawModules.where((b) {
         final text = plainTitle(b);
         if (text == 'tâches' || text == 'taches') return false;
         return true;
      }).toList();

      // Always inject the virtual Récurrence block at position 0
      final hasRec = modules.any((b) {
         final t = plainTitle(b);
         return t.contains('récurrence') || t.contains('recurrence');
      });
      if (!hasRec) {
         final virtualRec = Block(
           id: 'virtual_recurrence',
           content: 'Récurrence',
           type: BlockType.note,
           childrenIds: [],
           createdAt: DateTime.now(),
           updatedAt: DateTime.now(),
         );
         modules.insert(0, virtualRec);
      }

      if (modules.isEmpty) {
         return Center(
            child: Column(
               mainAxisAlignment: MainAxisAlignment.center,
               children: [
                  Icon(LucideIcons.ghost, color: Colors.white10, size: 48),
                  SizedBox(height: 16),
                  Text(
                    "Aucun module actif",
                    style: TextStyle(color: Colors.white30),
                  ),
                  Text(
                    "Activez-les depuis le Rack",
                    style: TextStyle(color: Colors.white12, fontSize: 10),
                  ),
               ],
            ),
         );
      }

      return SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: GridView.builder(
            padding: const EdgeInsets.only(top: 16, bottom: 24),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 0.85, 
            ),
            itemCount: modules.length,
            itemBuilder: (context, index) {
              final block = modules[index];
              return BentoTileBuilder.build(block); 
            },
          ),
        ),
      );
   }
}

class BentoTileBuilder {
   static Widget build(Block block) {
      // Always extract plain text from Quill JSON
      final title = BlockService.getPlainText(block.content).toLowerCase().trim();
      final layout = block.layoutMode ?? '';

      // Virtual Récurrence block (always first)
      if (block.id == 'virtual_recurrence' || title.contains('récurrence') || title.contains('recurrence')) {
          return const ShowcaseRecurrenceWidget();
      }

      // ── PRIORITY 1: layoutMode (most reliable) ─────────────────────────────
      if (layout == 'appointment_list') return ShowcaseRdvTile(block: block);
      if (layout == 'idea_playlist')    return ShowcaseIdeaWidget(block: block);
      if (layout == 'creditor_list' || layout == 'debt_list') return ShowcaseFinanceWidget(block: block);
      if (layout == 'checklist_focus') {
         // Distinguish À Faire vs Achats via title
         if (title.contains('achat') || title.contains('course') || title.contains('shopping')) {
            return ShowcaseShoppingTile(block: block);
         }
         return ShowcaseTodoWidget(block: block);
      }

      // ── PRIORITY 2: title keywords (fallback) ──────────────────────────────
      if (title.contains('rdv') || title.contains('agenda') || title.contains('calendrier')) {
          return ShowcaseRdvTile(block: block);
      }
      if (title.contains('achat') || title.contains('course')) {
         return ShowcaseShoppingTile(block: block);
      }
      if (title.contains('à faire') || title.contains('a faire') || title == 'tâches' || title == 'todo') {
          return ShowcaseTodoWidget(block: block);
      }
      if (title.contains('idé') || title.contains('idea')) {
         return ShowcaseIdeaWidget(block: block);
      }
      if (title.contains('créancier') || title.contains('dette') || title.contains('finance') || title.contains('budget')) {
         return ShowcaseFinanceWidget(block: block);
      }

      // ── PRIORITY 3: data-driven (checklist content) ────────────────────────
      if (block.checklist != null && block.checklist!.isNotEmpty) {
         if (block.checklist!.any((i) => i.isDaily || i.recurrenceType != null)) {
            return ShowcaseFocusTile(block: block);
         }
         return ShowcaseChecklistWidget(block: block);
      }

      // Default: generic checklist view
      return ShowcaseChecklistWidget(block: block);
   }
}


// ... ModuleRack & WeekRibbon remain same ... 
// (Wait, do I need to copy them back in? Yes, default_api:write_to_file overwrites)
// I will include them to keep the file complete.

class ModuleRack extends StatelessWidget {
  const ModuleRack({super.key});

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final modules = blockService.getStrictModules(); 
    
    return Container(
      height: 70,
      width: double.infinity,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
         color: Colors.white.withOpacity(0.05), // Glassy
         borderRadius: BorderRadius.circular(35), 
         border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: modules.isEmpty 
        ? const Text("Aucun module disponible", style: TextStyle(color: Colors.white24, fontSize: 10))
        : ListView.builder(
            scrollDirection: Axis.horizontal,
            shrinkWrap: true,
            itemCount: modules.length,
            itemBuilder: (context, index) {
               final block = modules[index];
               return _buildModuleButton(blockService, block);
            },
        ),
    );
  }
  
  Widget _buildModuleButton(BlockService service, Block block) {
     final isActive = block.isShowcaseActive;
     final accentColor = _determineColor(block);
     final icon = _determineIcon(block);
     
     return Padding(
       padding: const EdgeInsets.symmetric(horizontal: 8),
       child: GestureDetector(
          onTap: () {
             service.toggleShowcase(block.id);
             HapticFeedback.lightImpact();
          },
          child: AnimatedContainer(
             duration: const Duration(milliseconds: 200),
             width: 48,
             height: 48,
             decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isActive ? accentColor.withOpacity(0.2) : Colors.transparent,
                border: Border.all(
                   color: isActive ? accentColor : Colors.white10,
                   width: 1.5,
                ),
                boxShadow: isActive ? [
                   BoxShadow(color: accentColor.withOpacity(0.3), blurRadius: 8, spreadRadius: -2)
                ] : [],
             ),
             child: Icon(
                icon,
                color: isActive ? accentColor : Colors.white24,
                size: 20,
             ),
          ),
       ),
     );
  }

  Color _determineColor(Block block) {
     final title = block.content.trim().toLowerCase();
     // RDV
     if (title.contains('rdv') || title.contains('agenda')) return Colors.purpleAccent;
     // SHOPPING
     if (title.contains('achat') || title.contains('course')) return Colors.greenAccent;
     // IDEAS
     if (title.contains('idé') || title.contains('idea')) return Colors.amber;
     // FINANCE
     if (block.layoutMode == 'creditor_list' || title.contains('créancier')) return Colors.tealAccent;
     if (block.layoutMode == 'debt_list' || title.contains('dette')) return Colors.pinkAccent;
     
     return Colors.cyanAccent;
  }

  IconData _determineIcon(Block block) {
     final title = block.content.trim().toLowerCase();
     // RDV
     if (title.contains('rdv') || title.contains('agenda')) return LucideIcons.calendarClock;
     // SHOPPING
     if (title.contains('achat') || title.contains('course')) return LucideIcons.shoppingBag;
     // IDEAS
     if (title.contains('idé') || title.contains('idea')) return LucideIcons.lightbulb;
     // FINANCE
     if (block.layoutMode == 'creditor_list' || title.contains('créancier')) return LucideIcons.arrowDownCircle;
     if (block.layoutMode == 'debt_list' || title.contains('dette')) return LucideIcons.arrowUpCircle;
     
     if (block.checklist != null && block.checklist!.isNotEmpty) return LucideIcons.checkSquare;
     return LucideIcons.box;
  }
}

class WeekRibbon extends StatefulWidget {
  const WeekRibbon({super.key});

  @override
  State<WeekRibbon> createState() => _WeekRibbonState();
}

class _WeekRibbonState extends State<WeekRibbon> {
  late DateTime _now;
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final currentDayIndex = _now.weekday - 1; 
    final timeStr = DateFormat('HH:mm').format(_now);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. DAYS CAPSULE
        Container(
           padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
           decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.08), // Dark Capsule
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.white.withOpacity(0.05)),
           ),
           child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(7, (index) {
                 final isToday = index == currentDayIndex;
                 return Padding(
                   padding: const EdgeInsets.symmetric(horizontal: 6.0),
                   child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                         Container(
                            width: 24, height: 24,
                            alignment: Alignment.center,
                            decoration: isToday ? const BoxDecoration(
                               color: Colors.white,
                               shape: BoxShape.circle
                            ) : null,
                            child: Text(
                              days[index],
                              style: TextStyle(
                                 color: isToday ? Colors.black : Colors.white30,
                                 fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                                 fontSize: 12,
                              ),
                            ),
                         ),
                         if (isToday)
                           Container(
                              margin: const EdgeInsets.only(top: 4),
                              width: 4, height: 4,
                              decoration: const BoxDecoration(
                                 color: Colors.cyanAccent,
                                 shape: BoxShape.circle,
                                 boxShadow: [BoxShadow(color: Colors.cyanAccent, blurRadius: 4)],
                              ),
                           )
                      ],
                   ),
                 );
              }),
           ),
        ),

        const SizedBox(height: 30), // Space between Capsule and Time

        // 2. BIG TIME
        Text(
           timeStr,
           style: const TextStyle(
              fontSize: 72, 
              fontWeight: FontWeight.w200,
              color: Colors.white,
              letterSpacing: -3,
              height: 1.0,
              fontFamily: 'Inter', 
           ),
        ),
      ],
    );
  }
}
