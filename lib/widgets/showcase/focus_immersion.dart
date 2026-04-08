import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../services/block_service.dart';
import '../../models/block_model.dart';

class FocusImmersionPage extends StatefulWidget {
  final String blockId;
  const FocusImmersionPage({super.key, required this.blockId});

  @override
  State<FocusImmersionPage> createState() => _FocusImmersionPageState();
}

class _FocusImmersionPageState extends State<FocusImmersionPage> {
  // Shuffle seeds for Section B (refreshed once per page open)
  late int _shuffleSeed;

  @override
  void initState() {
    super.initState();
    _shuffleSeed = Random().nextInt(100000);
  }

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final allBlocks = blockService.getAllBlocks();
    final allModules = blockService.getStrictModules();

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd   = DateTime(now.year, now.month, now.day, 23, 59, 59);

    // ── Helpers ──────────────────────────────────────────────────────────────

    bool isItemDueToday(ChecklistItem i) {
      if (i.nextOccurrence != null && i.nextOccurrence!.isAfter(todayEnd)) return false;
      if (i.nextOccurrence != null) return true;
      if (i.isDaily || i.recurrenceType == RecurrenceType.daily) return true;
      if (i.recurrenceType == null) return true; // ponctual → Section B, handled separately
      if (i.recurrenceType == RecurrenceType.weekly) {
        final days = i.weekDays ?? [];
        if (days.isEmpty) return true;
        return days.contains(now.weekday);
      }
      return true;
    }

    bool isBlockDueToday(Map rec) {
      final s = rec['nextDueDate'] as String?;
      if (s == null) {
        final unit = (rec['unit'] as String?) ?? 'days';
        if (unit == 'weeks') {
          final raw = rec['weekDays'];
          if (raw != null) {
            final days = (raw as List).map((e) => e as int).toList();
            if (days.isNotEmpty) return days.contains(now.weekday);
          }
        }
        return true;
      }
      final d = DateTime.tryParse(s);
      return d == null || !d.isAfter(todayEnd);
    }

    bool isItemOverdue(ChecklistItem i) =>
        i.nextOccurrence != null && i.nextOccurrence!.isBefore(todayStart);

    bool isBlockOverdue(Map rec) {
      final s = rec['nextDueDate'] as String?;
      if (s == null) return false;
      final d = DateTime.tryParse(s);
      return d != null && d.isBefore(todayStart);
    }

    /// True only if item is strictly daily (not just due today by default)
    bool isStrictlyDaily(ChecklistItem i) =>
        i.isDaily || i.recurrenceType == RecurrenceType.daily;

    // ── Data collection ───────────────────────────────────────────────────────

    // Section A: recurring items due today (checklist items + global blocks)
    final sectionA = <Map<String, dynamic>>[];
    // Section B: ponctual tasks
    final sectionB = <Map<String, dynamic>>[];
    // Done pile
    final allDone  = <Map<String, dynamic>>[];

    for (final module in allModules) {
      if (module.checklist == null) continue;
      for (final i in module.checklist!) {
        final isRecurring = i.isDaily || i.recurrenceType != null;
        if (i.isChecked) {
          allDone.add({
            'text': i.text, 'isGlobal': false,
            'blockId': module.id, 'itemId': i.id, 'item': i,
          });
        } else if (isRecurring) {
          if (isItemDueToday(i)) {
            sectionA.add({
              'text': i.text, 'isGlobal': false,
              'blockId': module.id, 'itemId': i.id, 'item': i,
              'isOverdue': isItemOverdue(i),
              'isStrictlyDaily': isStrictlyDaily(i),
            });
          }
        } else {
          sectionB.add({
            'text': i.text, 'isGlobal': false,
            'blockId': module.id, 'itemId': i.id, 'item': i,
          });
        }
      }
    }

    // Global recurring blocks (metadata-based)
    for (final b in allBlocks) {
      if (b.isDeleted || b.metadata?['recurrence'] == null) continue;
      final rec = b.metadata!['recurrence'] as Map;
      String text = BlockService.getPlainText(b.content);
      if (b.isCompleted) {
        allDone.add({'text': text, 'isGlobal': true, 'blockId': b.id, 'rec': rec});
      } else if (isBlockDueToday(rec)) {
        final unit = (rec['unit'] as String?) ?? 'days';
        final isDaily = unit == 'days' && ((rec['interval'] ?? 1) as num).toInt() == 1;
        sectionA.add({
          'text': text, 'isGlobal': true, 'blockId': b.id, 'rec': rec,
          'isOverdue': isBlockOverdue(rec),
          'isStrictlyDaily': isDaily,
        });
      }
    }

    // Sort Section A: overdue first, then alphabetical
    sectionA.sort((a, b) {
      final aO = a['isOverdue'] as bool? ?? false;
      final bO = b['isOverdue'] as bool? ?? false;
      if (aO && !bO) return -1;
      if (!aO && bO) return 1;
      return (a['text'] as String).compareTo(b['text'] as String);
    });

    // Shuffle Section B with stable seed (refreshed once per open)
    final rng = Random(_shuffleSeed);
    final shuffledB = [...sectionB]..shuffle(rng);

    // Stats
    final totalToday = sectionA.length + sectionB.length;
    final doneToday = allDone.length;

    const Color _green  = Color(0xFF00E676);
    const Color _orange = Color(0xFFFF9800);
    const Color _teal   = Color(0xFF1DE9B6);

    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ────────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(LucideIcons.arrowLeft, color: Colors.white30, size: 22),
                  ),
                  const Spacer(),
                  const Text(
                    'TÂCHES DU JOUR',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2.0,
                    ),
                  ),
                  const Spacer(),
                  // Stats ratio
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _green.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _green.withOpacity(0.2)),
                    ),
                    child: Text(
                      '$doneToday/${totalToday + doneToday}',
                      style: const TextStyle(
                        color: _green,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Content ───────────────────────────────────────────────────────
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  // ── SECTION A: Récurrences ─────────────────────────────────
                  if (sectionA.isNotEmpty) ...[
                    _SectionLabel(
                      label: 'RÉCURRENCES',
                      color: _teal,
                    ),
                    const SizedBox(height: 16),
                    ...sectionA.map((meta) => _RecurrenceItem(
                      meta: meta,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        final bs = context.read<BlockService>();
                        if (meta['isGlobal'] as bool) {
                          bs.completeRecurringBlock(meta['blockId']);
                        } else {
                          bs.toggleChecklistItem(meta['blockId'], meta['itemId']);
                        }
                      },
                    )),
                    const SizedBox(height: 32),
                  ],

                  // ── SECTION B: À Faire ─────────────────────────────────────
                  if (shuffledB.isNotEmpty) ...[
                    _SectionLabel(
                      label: 'À FAIRE',
                      color: const Color(0xFF00E5FF),
                    ),
                    const SizedBox(height: 16),
                    ...shuffledB.map((meta) => _PonctualItem(
                      meta: meta,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        context.read<BlockService>().toggleChecklistItem(
                          meta['blockId'], meta['itemId'],
                        );
                      },
                    )),
                    const SizedBox(height: 32),
                  ],

                  // ── Empty state ────────────────────────────────────────────
                  if (sectionA.isEmpty && shuffledB.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 80),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(LucideIcons.checkCircle2,
                                color: _green.withOpacity(0.3), size: 48),
                            const SizedBox(height: 16),
                            Text(
                              "Rien à faire aujourd'hui ✓",
                              style: TextStyle(
                                  color: Colors.white.withOpacity(0.3),
                                  fontSize: 16,
                                  fontStyle: FontStyle.italic),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // ── Done / Undo ────────────────────────────────────────────
                  if (allDone.isNotEmpty) ...[
                    Divider(color: Colors.white.withOpacity(0.05)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'TERMINÉ',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.25),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5),
                      ),
                    ),
                    ...allDone.map((meta) => _DoneItem(
                      meta: meta,
                      onUndo: () {
                        HapticFeedback.selectionClick();
                        if (!(meta['isGlobal'] as bool)) {
                          context.read<BlockService>().toggleChecklistItem(
                            meta['blockId'], meta['itemId'],
                          );
                        }
                      },
                    )),
                    const SizedBox(height: 24),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final Color color;
  const _SectionLabel({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 6, height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.8,
          ),
        ),
      ],
    );
  }
}

/// Section A item — recurring task with discipline dots or overdue tag
class _RecurrenceItem extends StatelessWidget {
  final Map<String, dynamic> meta;
  final VoidCallback onTap;
  const _RecurrenceItem({required this.meta, required this.onTap});

  static const Color _green  = Color(0xFF00E676);
  static const Color _orange = Color(0xFFFF9800);

  @override
  Widget build(BuildContext context) {
    final text          = meta['text'] as String;
    final isOverdue     = meta['isOverdue'] as bool? ?? false;
    final isDaily       = meta['isStrictlyDaily'] as bool? ?? false;
    final dotColor      = isOverdue ? _orange : _green;

    // Build discipline dots (7 days). For non-daily overdue we just show label.
    // For daily items, we show 7 dots representing the week.
    // Since we don't store per-day history yet, we use a placeholder:
    // - today (index = weekday-1): empty circle (to do)
    // - past days: grey (no history data, honest placeholder)
    final int todayDot = DateTime.now().weekday - 1; // 0=Mon…6=Sun

    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 28.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Circle indicator ───────────────────────────────────────────
            Container(
              width: 24, height: 24,
              decoration: BoxDecoration(
                color: dotColor.withOpacity(0.15),
                shape: BoxShape.circle,
                border: Border.all(color: dotColor, width: 2),
              ),
              child: Center(
                child: Container(
                  width: 9, height: 9,
                  decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
              ),
            ),
            const SizedBox(width: 16),

            // ── Text + sub-line ────────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: TextStyle(
                      color: isOverdue ? _orange : Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Daily → 7 discipline dots
                  if (isDaily)
                    _DisciplineDots(todayDotIndex: todayDot)
                  // Non-daily overdue → label
                  else if (isOverdue)
                    const Text(
                      'En retard',
                      style: TextStyle(
                        color: _orange,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.0,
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
}

/// 7 dots representing Mon→Sun. Today = empty teal. Past = grey. Future = very dim.
class _DisciplineDots extends StatelessWidget {
  final int todayDotIndex; // 0 = Monday, 6 = Sunday

  const _DisciplineDots({required this.todayDotIndex});

  static const List<String> _labels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(7, (i) {
        final isPast   = i < todayDotIndex;
        final isToday  = i == todayDotIndex;
        final isFuture = i > todayDotIndex;

        Color dotColor;
        if (isToday)       dotColor = const Color(0xFF1DE9B6); // teal = today
        else if (isPast)   dotColor = Colors.white12;           // grey = missed/past
        else               dotColor = Colors.white.withOpacity(0.05); // dim future

        return Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Column(
            children: [
              Container(
                width: 7, height: 7,
                decoration: BoxDecoration(
                  color: isToday ? Colors.transparent : dotColor,
                  shape: BoxShape.circle,
                  border: isToday
                      ? Border.all(color: const Color(0xFF1DE9B6), width: 1.5)
                      : null,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

/// Section B item — ponctual task (no recurrence)
class _PonctualItem extends StatelessWidget {
  final Map<String, dynamic> meta;
  final VoidCallback onTap;
  const _PonctualItem({required this.meta, required this.onTap});

  static const Color _cyan = Color(0xFF00E5FF);

  @override
  Widget build(BuildContext context) {
    final text = meta['text'] as String;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24.0),
        child: Row(
          children: [
            Container(
              width: 24, height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _cyan.withOpacity(0.5), width: 1.5),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Color(0xFFB0E0F0),
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Done item (strikethrough + undo)
class _DoneItem extends StatelessWidget {
  final Map<String, dynamic> meta;
  final VoidCallback onUndo;
  const _DoneItem({required this.meta, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    final text     = meta['text'] as String;
    final isGlobal = meta['isGlobal'] as bool? ?? false;
    return GestureDetector(
      onTap: onUndo,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            const Icon(LucideIcons.checkCircle, color: Colors.white24, size: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.white24,
                  fontSize: 16,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: Colors.white24,
                ),
              ),
            ),
            if (!isGlobal)
              const Icon(LucideIcons.undo2, color: Colors.white24, size: 14),
          ],
        ),
      ),
    );
  }
}
