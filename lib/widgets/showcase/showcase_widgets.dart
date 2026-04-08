import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../../models/block_model.dart';
import '../../models/agenda_event_model.dart';
import '../../services/block_service.dart';
import '../../utils/time_format_utils.dart';
import '../../pages/block_page.dart';
import '../../widgets/add_appointment_dialog.dart';
import 'shopping_immersion.dart';
import 'focus_immersion.dart';
import 'rdv_immersion.dart';
import 'ideas_immersion.dart';
import 'finance_immersion.dart';
import 'todo_immersion.dart';

// --- GLASS TILES (Iconic Redesign) ---

// REUSABLE GLASS CONTAINER
class GlassTile extends StatelessWidget {
   final Widget child;
   final VoidCallback? onTap;
   
   const GlassTile({super.key, required this.child, this.onTap});

   @override
   Widget build(BuildContext context) {
      return GestureDetector(
         onTap: onTap,
         child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: BackdropFilter(
               filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
               child: Container(
                  decoration: BoxDecoration(
                     color: Colors.grey.withOpacity(0.12), // Subtle Glass
                     borderRadius: BorderRadius.circular(30),
                     border: Border.all(color: Colors.white10, width: 0.5),
                  ),
                  child: child,
               ),
            ),
         ),
      );
   }
}

class ShowcaseRdvTile extends StatelessWidget {
  final Block block;
  const ShowcaseRdvTile({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    // =============================================
    // UNIFIED AGENDA DATA
    // =============================================
    final blockService = context.watch<BlockService>();
    final agenda = blockService.getGlobalAgenda();
    
    // Find NEXT upcoming global event
    AgendaEvent? nextEvent;
    if (agenda.isNotEmpty) {
       nextEvent = agenda.first;
    }
    
    // Satellite Counter (+N)
    final extraCount = agenda.length > 1 ? agenda.length - 1 : 0;
    
    // Format Display
    double progress = 0.1;
    String mainText = "Aucun";
    String subText = "";
    String label = "rÃªve prÃ©vu";
    Color accentColor = Colors.purpleAccent;

    if (nextEvent != null) {
       final now = DateTime.now();
       final diff = nextEvent.date.difference(now);
       final fmt = getFormattedDuration(diff, isFullText: false);
       mainText = fmt.number;
       subText = fmt.unit;
       progress = fmt.progress;
       label = nextEvent.title;
       accentColor = nextEvent.color;
    }

    return GlassTile(
      onTap: () => Navigator.of(context).push(
         PageRouteBuilder(
            pageBuilder: (_, __, ___) => RdvImmersionPage(blockId: block.id),
            transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
         )
      ),
      child: Stack(
         children: [
             // 1. CENTER GAUGE & TEXT
             Center(
                child: Column(
                   mainAxisAlignment: MainAxisAlignment.center,
                   children: [
                      const SizedBox(height: 8), // Visual offset for title
                      SizedBox(
                         width: 60, height: 60, 
                         child: Stack(
                            alignment: Alignment.center,
                            children: [
                               CustomPaint(
                                  size: Size(60, 60),
                                  painter: ThickDonutPainter(
                                     progress: progress, 
                                     color: accentColor,
                                     trackColor: Colors.white10,
                                     strokeWidth: 8.0, // Thicker
                                  ),
                               ),
                               Padding(
                                 padding: const EdgeInsets.all(10.0),
                                 child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                       mainAxisSize: MainAxisSize.min,
                                       children: [
                                          Text(
                                             mainText,
                                             style: const TextStyle(
                                                color: Colors.white, 
                                                fontSize: 20, 
                                                fontWeight: FontWeight.bold,
                                                height: 1.1,
                                             ),
                                          ),
                                          if (subText.isNotEmpty)
                                             Text(
                                                subText,
                                                style: const TextStyle(
                                                   color: Colors.white54, 
                                                   fontSize: 9, 
                                                   fontWeight: FontWeight.w500,
                                                ),
                                             ),
                                       ],
                                    ),
                                 ),
                               ),
                            ],
                         ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                         padding: const EdgeInsets.symmetric(horizontal: 8),
                         child: Text(
                            label,
                            style: TextStyle(color: accentColor.withOpacity(0.8), fontSize: 11, fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                         ),
                      ),
                   ],
                ),
             ),
             
             // 2. SATELLITE COUNTER (TopRight)
             if (extraCount > 0)
                Positioned(
                   top: 12, right: 12,
                   child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                         color: Colors.grey[800],
                         borderRadius: BorderRadius.circular(12),
                         border: Border.all(color: Colors.white12),
                      ),
                      child: Text(
                         "+$extraCount",
                         style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                   ),
                ),
         ],
      ),
    );
  }
  void _handleEventTap(BuildContext context, AgendaEvent event) {
    if (event.blockId == null) return;
    
    final blockService = context.read<BlockService>();
    final block = blockService.getBlockSync(event.blockId!);
    if (block == null) return;

    switch (event.type) {
      case 'rdv':
        _showEditRdv(context, blockService, block);
        break;
        
      case 'dette':
      case 'creance':
        final isCredit = event.type == 'creance';
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => FinanceImmersionPage(
            blockId: block.parentId ?? '', 
            isCredit: isCredit,
            focusBlockId: block.id,
          )
        ));
        break;

      case 'rappel_note':
      case 'rappel_liste':
      case 'rappel_idee':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: event.blockId!)));
        break;

      default:
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: event.blockId!)));
    }
  }

  void _showEditRdv(BuildContext context, BlockService blockService, Block block) {
    final dateStr = block.metadata?['appointmentDate'];
    final date = dateStr != null ? DateTime.tryParse(dateStr) : null;

    showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AddAppointmentDialog(
        initialData: {
          'title': blockService.cleanText(block.content),
          'date': date,
          'address': block.metadata?['address'],
          'notes': block.metadata?['notes'],
        },
      ),
    ).then((result) {
      if (result != null) {
        blockService.updateAppointment(
          block.id,
          title: result['title'],
          date: result['date'],
          address: result['address'],
          notes: result['notes'],
        );
      }
    });
  }
}

class ShowcaseFocusTile extends StatelessWidget {
  final Block block;
  const ShowcaseFocusTile({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    int total = 0;
    int done = 0;
    if (block.checklist != null) {
       total = block.checklist!.length;
       done = block.checklist!.where((x) => x.isChecked).length;
    }
    int remaining = total - done; 
    double progress = total == 0 ? 0 : done / total;

    return GlassTile(
      onTap: () => Navigator.of(context).push(
         PageRouteBuilder(
            pageBuilder: (_, __, ___) => FocusImmersionPage(blockId: block.id),
            transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
         )
      ),
      child: Column(
         mainAxisAlignment: MainAxisAlignment.center,
         children: [
            const Spacer(),
            SizedBox(
               width: 70, height: 70,
               child: Stack(
                  alignment: Alignment.center,
                  children: [
                     CustomPaint(
                        size: Size(70, 70),
                        painter: ThickDonutPainter(
                           progress: progress, 
                           color: Colors.cyanAccent,
                           trackColor: Colors.white10
                        ),
                     ),
                     Icon(LucideIcons.target, color: Colors.white, size: 28),
                  ],
               ),
            ),
            const SizedBox(height: 12),
            Text(
               "$remaining PrioritÃ©s",
               style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
         ],
      ),
    );
  }
}

class ShowcaseShoppingTile extends StatelessWidget {
  final Block block;
  const ShowcaseShoppingTile({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    int total = 0;
    int done = 0;
    if (block.checklist != null) {
       total = block.checklist!.length;
       done = block.checklist!.where((x) => x.isChecked).length;
    }
    int remaining = total - done;
    double progress = total == 0 ? 0 : done / total;

    return GlassTile(
      onTap: () => Navigator.of(context).push(
         PageRouteBuilder(
            pageBuilder: (_, __, ___) => ShoppingImmersionPage(blockId: block.id),
            transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
         )
      ),
      child: Column(
         mainAxisAlignment: MainAxisAlignment.center,
         children: [
            const Spacer(),
            SizedBox(
               width: 70, height: 70,
               child: Stack(
                  alignment: Alignment.center,
                  children: [
                     CustomPaint(
                        size: Size(70, 70),
                        painter: ThickDonutPainter(
                           progress: progress, 
                           color: const Color(0xFF39FF14), 
                           trackColor: Colors.white10
                        ),
                     ),
                     Icon(LucideIcons.shoppingBag, color: Colors.white, size: 28),
                  ],
               ),
            ),
            const SizedBox(height: 12),
            Text(
               "$remaining articles",
               style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
         ],
      ),
    );
  }
}

class ShowcaseIdeaWidget extends StatelessWidget {

  final Block block;
  const ShowcaseIdeaWidget({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    // IMPORT CHECK: blocks children to get ideas stats
    final blockService = context.watch<BlockService>();
    final allBlocks = blockService.getAllBlocks();
    final children = block.childrenIds
       .map((id) => allBlocks.firstWhere((b) => b.id == id, orElse: () => Block(id: 'x', content: '', type: BlockType.note, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now())))
       .where((b) => b.id != 'x' && !b.isDeleted)
       .toList();

    int total = children.length;
    int active = children.where((b) => b.ideaStatus == 1).length;
    int waiting = children.where((b) => b.ideaStatus == 0).length;
    // others or done could be the rest, but user specific "Le reste" for grey segment.

    return GlassTile(
      onTap: () => Navigator.of(context).push(
         PageRouteBuilder(
            pageBuilder: (_, __, ___) => IdeasImmersionPage(blockId: block.id),
            transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
         )
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 1. GAUGE & ICON
          Center(
             child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                   SizedBox(
                      width: 70, height: 70,
                      child: Stack(
                         alignment: Alignment.center,
                         children: [
                            CustomPaint(
                               size: Size(70, 70),
                               painter: IdeaSegmentedGauge(
                                  total: total,
                                  active: active,
                                  waiting: waiting,
                               ),
                            ),
                            Icon(LucideIcons.lightbulb, color: Colors.amberAccent, size: 28),
                         ],
                      ),
                   ),
                   const SizedBox(height: 12),
                   Text(
                      "$total IdÃ©es",
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                   ),
                   const SizedBox(height: 4),
                   Text(
                      "$waiting en attente, $active en cours",
                      style: const TextStyle(color: Colors.white54, fontSize: 10),
                   ),
                ],
             ),
          ),
        ],
      ),
    );
  }
}

class IdeaSegmentedGauge extends CustomPainter {
  final int total;
  final int active;
  final int waiting;

  IdeaSegmentedGauge({required this.total, required this.active, required this.waiting});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final strokeWidth = 6.0;
    
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    if (total == 0) {
       paint.color = Colors.white10;
       canvas.drawCircle(center, radius - strokeWidth/2, paint);
       return;
    }

    // Calculate angles
    // We want gaps between segments.
    // Total sweep available = 360 - (gaps). Let's say 3 gaps of 10 degrees if we have 3 segments.
    
    double startAngle = -3.14159 / 2; // Start from top
    
    // Segments: Active (Blue), Waiting (Green), Rest (Grey)
    final rest = total - active - waiting;
    
    final List<({double pct, Color color})> segments = [];
    if (active > 0) segments.add((pct: active / total, color: Colors.blueAccent)); // Blue for Active
    if (waiting > 0) segments.add((pct: waiting / total, color: Colors.greenAccent)); // Green for Waiting
    if (rest > 0) segments.add((pct: rest / total, color: Colors.white10));
    
    // If only 1 segment, draw full circle
    if (segments.length == 1) {
       paint.color = segments.first.color;
       canvas.drawCircle(center, radius - strokeWidth/2, paint);
       return;
    }

    const gapDegrees = 8.0;
    final gapRad = gapDegrees * (3.14159 / 180);
    final totalGapRad = gapRad * segments.length;
    final availableSweep = (2 * 3.14159) - totalGapRad;

    for (final seg in segments) {
       final sweep = seg.pct * availableSweep;
       paint.color = seg.color;
       
       canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius - strokeWidth/2),
          startAngle,
          sweep,
          false,
          paint
       );
       
       startAngle += sweep + gapRad;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class ShowcaseChecklistWidget extends StatelessWidget {
  final Block block;
  const ShowcaseChecklistWidget({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
     int count = block.checklist?.where((i) => !i.isChecked).length ?? 0;
     return GlassTile(
       onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: block.id))),
       child: Column(
         mainAxisAlignment: MainAxisAlignment.center,
         children: [
            Container(
               padding: EdgeInsets.all(16),
               decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue.withOpacity(0.1),
                  border: Border.all(color: Colors.blueAccent, width: 2),
               ),
               child: Icon(LucideIcons.checkSquare, color: Colors.blueAccent, size: 28),
            ),
            const SizedBox(height: 12),
            Text(
               "$count TÃ¢ches",
               style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
            ),
         ],
       ),
    );
  }
}

class ShowcaseGenericWidget extends StatelessWidget {
  final Block block;
  const ShowcaseGenericWidget({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    return GlassTile(
      child: Center(
         child: Icon(LucideIcons.box, color: Colors.white10),
      ),
    );
  }
}

class ThickDonutPainter extends CustomPainter {
   final double progress;
   final Color color;
   final Color trackColor;
   final double strokeWidth;
   
   ThickDonutPainter({
      required this.progress, 
      required this.color, 
      required this.trackColor,
      this.strokeWidth = 10.0,
   });

   @override
   void paint(Canvas canvas, Size size) {
      final center = Offset(size.width / 2, size.height / 2);
      final radius = size.width / 2;
      // used this.strokeWidth 

      final bgPaint = Paint()
         ..color = trackColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth;

      final fgPaint = Paint()
         ..color = color
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth
         ..strokeCap = StrokeCap.round;

      canvas.drawCircle(center, radius - strokeWidth/2, bgPaint);
      
      if (progress > 0) {
         final sweepAngle = 2 * 3.14159 * progress;
         canvas.drawArc(
            Rect.fromCircle(center: center, radius: radius - strokeWidth/2),
            -3.14159 / 2,
            sweepAngle,
            false,
            fgPaint
         );
      }
   }

   @override
   bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class ShowcaseFinanceWidget extends StatelessWidget {
  final Block block;
  const ShowcaseFinanceWidget({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    // Determine type based on REAL layoutMode
    final isCredit = block.layoutMode == 'creditor_list';
    final primaryColor = isCredit ? Colors.tealAccent : Colors.pinkAccent;

    // Read REAL data: children are person blocks (Travis, Jerome, Sofia...)
    final blockService = context.watch<BlockService>();
    final allBlocks = blockService.getAllBlocks();
    
    final personBlocks = block.childrenIds
       .map((id) => allBlocks.firstWhere((b) => b.id == id, orElse: () => Block(id: 'x', content: '', type: BlockType.debt, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now())))
       .where((b) => b.id != 'x' && !b.isDeleted)
       .toList();

    // Calculate REAL total & Count Transactions (Items)
    double totalAmount = 0.0;
    int activeItemCount = 0;
    
    for (var person in personBlocks) {
       final meta = person.metadata ?? {};
       final transactions = meta['transactions'];
       
       if (transactions is List) {
          for (var tx in transactions) {
             if (tx is Map && (tx['isPaid'] != true)) {
                final amt = ((tx['amount'] ?? 0) as num).toDouble();
                if (amt > 0) {
                   totalAmount += amt;
                   activeItemCount++;
                }
             }
          }
       } else {
          // Legacy
          final legacyAmount = ((meta['totalAmount'] ?? meta['amount'] ?? 0) as num).toDouble();
          final isPaid = meta['isPaid'] == true;
          if (!isPaid && legacyAmount > 0) {
              totalAmount += legacyAmount;
              activeItemCount++;
          }
       }
    }
    
    return GlassTile(
      onTap: () => Navigator.of(context).push(
         PageRouteBuilder(
            pageBuilder: (_, __, ___) => FinanceImmersionPage(blockId: block.id, isCredit: isCredit),
            transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
         )
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // BADGE
          if (activeItemCount > 0)
            Positioned(
              top: 12, right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isCredit ? Colors.teal.withOpacity(0.2) : Colors.pink.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isCredit ? Colors.tealAccent.withOpacity(0.3) : Colors.pinkAccent.withOpacity(0.3)),
                ),
                child: Row(
                   mainAxisSize: MainAxisSize.min,
                   children: [
                      Text(
                         "$activeItemCount",
                         style: TextStyle(
                            color: isCredit ? Colors.tealAccent : Colors.pinkAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.bold
                         ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                         isCredit ? LucideIcons.arrowDownCircle : LucideIcons.arrowUpCircle,
                         size: 10,
                         color: isCredit ? Colors.tealAccent : Colors.pinkAccent,
                      )
                   ],
                ),
              ),
            ),

          // GAUGE & AMOUNT
          Center(
             child: SizedBox(
                width: 70, height: 70,
                child: Stack(
                   alignment: Alignment.center,
                   children: [
                      /* 
                      CustomPaint(
                         size: const Size(70, 70),
                         painter: FinanceSegmentedGauge(
                            count: activeItemCount, 
                            color: primaryColor,
                         ),
                      ),
                      */
                      // Simplified Gauge for now or keep previous? 
                      // Keeping previous logic but with new count
                      CustomPaint(
                         size: const Size(70, 70),
                         painter: FinanceSegmentedGauge(
                            count: activeItemCount, 
                            color: primaryColor,
                         ),
                      ),
                      Column(
                         mainAxisAlignment: MainAxisAlignment.center,
                         children: [
                            Text(
                               isCredit 
                                  ? "\$${totalAmount.toStringAsFixed(0)}"
                                  : "-\$${totalAmount.toStringAsFixed(0)}",
                               style: TextStyle(
                                  color: Colors.white, 
                                  fontSize: 14, 
                                  fontWeight: FontWeight.bold,
                                  shadows: [
                                     BoxShadow(color: primaryColor.withOpacity(0.8), blurRadius: 10)
                                  ]
                               ),
                            ),
                            Text(
                               isCredit ? "OWED" : "DUE",
                               style: TextStyle(color: Colors.white30, fontSize: 8, letterSpacing: 1),
                            )
                         ],
                      )
                   ],
                ),
             ),
          ),
          
          // LABEL
          Positioned(
             bottom: 12,
             child: Text(
                isCredit ? "CRÃ‰ANCIERS" : "DETTES",
                style: TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.bold),
             ),
          )
        ],
      ),
    );
  }
}

class FinanceSegmentedGauge extends CustomPainter {
  final int count;
  final Color color;

  FinanceSegmentedGauge({required this.count, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final strokeWidth = 6.0;
    
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    if (count == 0) {
       final bgPaint = Paint()
         ..color = Colors.white10
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth;
       canvas.drawCircle(center, radius - strokeWidth/2, bgPaint);
       return;
    }

    final segments = count > 8 ? 8 : count; // Cap segments visually
    const gapDegrees = 15.0;
    final gapRad = gapDegrees * (3.14159 / 180);
    final availableSweep = (2 * 3.14159) - (gapRad * segments);
    final segmentSweep = availableSweep / segments;
    
    double startAngle = -3.14159 / 2;

    for (int i = 0; i < segments; i++) {
       canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius - strokeWidth/2),
          startAngle,
          segmentSweep,
          false,
          paint
       );
       startAngle += segmentSweep + gapRad;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class ShowcaseTodoWidget extends StatefulWidget {
  final Block block;
  const ShowcaseTodoWidget({super.key, required this.block});

  @override
  State<ShowcaseTodoWidget> createState() => _ShowcaseTodoWidgetState();
}

class _ShowcaseTodoWidgetState extends State<ShowcaseTodoWidget> {
  String? _recentlyCheckedId;
  bool _showUndo = false;

  static const Color _cyan = Color(0xFF00E5FF);

  void _handleCheck(BuildContext context, BlockService service, String itemId) {
    setState(() {
      _recentlyCheckedId = itemId;
      _showUndo = true;
    });
    service.toggleChecklistItem(widget.block.id, itemId);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted && _recentlyCheckedId == itemId) {
        setState(() { _showUndo = false; _recentlyCheckedId = null; });
      }
    });
  }

  void _handleUndo(BuildContext context, BlockService service) {
    if (_recentlyCheckedId != null) {
      service.toggleChecklistItem(widget.block.id, _recentlyCheckedId!);
      setState(() { _showUndo = false; _recentlyCheckedId = null; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final allItems = widget.block.checklist ?? [];

    // Only punctual tasks (no recurrence)
    final punctual = allItems.where((i) => !(i.isDaily || i.recurrenceType != null)).toList();
    final total = punctual.length;
    final doneCount = punctual.where((i) => i.isChecked).length;
    final remaining = punctual.where((i) => !i.isChecked).toList();
    final progress = total == 0 ? 0.0 : doneCount / total;
    final nextThree = remaining.take(3).toList();

    return GlassTile(
      onTap: () => Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => TodoImmersionPage(blockId: widget.block.id),
          transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
        ),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // â”€â”€ Header: icon + title + gauge â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                Row(
                  children: [
                    SizedBox(
                      width: 44, height: 44,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(44, 44),
                            painter: ThickDonutPainter(
                              progress: progress,
                              color: _cyan,
                              trackColor: Colors.white10,
                              strokeWidth: 5.0,
                            ),
                          ),
                          Icon(LucideIcons.listTodo, color: _cyan, size: 18),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ã€ Faire',
                            style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            total == 0
                                ? 'Aucune tÃ¢che'
                                : '$doneCount/$total terminÃ©e${doneCount > 1 ? 's' : ''}',
                            style: const TextStyle(color: Colors.white38, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // â”€â”€ Body: Undo OR task list â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                Expanded(
                  child: _showUndo
                    ? Center(
                        child: GestureDetector(
                          onTap: () => _handleUndo(context, blockService),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            decoration: BoxDecoration(
                              color: _cyan.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: _cyan.withOpacity(0.4)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.undo2, color: _cyan, size: 14),
                                SizedBox(width: 8),
                                Text('Annuler', style: TextStyle(color: _cyan, fontSize: 12, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      )
                    : (nextThree.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(LucideIcons.checkCircle2, color: Colors.white12, size: 28),
                                const SizedBox(height: 8),
                                Text(
                                  'Tout est fait âœ“',
                                  style: TextStyle(color: Colors.white24, fontSize: 11, fontStyle: FontStyle.italic),
                                ),
                              ],
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: nextThree.map((item) => Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: GestureDetector(
                                onTap: () => _handleCheck(context, blockService, item.id),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 16, height: 16,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _cyan.withOpacity(0.08),
                                        border: Border.all(color: _cyan.withOpacity(0.6), width: 1.5),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        item.text,
                                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )).toList(),
                          )
                    ),
                ),
              ],
            ),
          ),

          // â”€â”€ Remaining count badge (top-right) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          if (remaining.length > 3)
            Positioned(
              top: 12, right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _cyan.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _cyan.withOpacity(0.3)),
                ),
                child: Text(
                  '+${remaining.length - 3}',
                  style: const TextStyle(color: _cyan, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ShowcaseRecurrenceWidget extends StatelessWidget {
  const ShowcaseRecurrenceWidget({super.key});

  static const Color _teal   = Color(0xFF1DE9B6);
  static const Color _orange = Color(0xFFFF9800);

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final allBlocks    = blockService.getAllBlocks();
    final allModules   = blockService.getStrictModules();

    final now        = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd   = DateTime(now.year, now.month, now.day, 23, 59, 59);

    bool isItemDueToday(ChecklistItem i) {
      if (i.nextOccurrence != null && i.nextOccurrence!.isAfter(todayEnd)) return false;
      if (i.nextOccurrence != null) return true;
      if (i.isDaily || i.recurrenceType == RecurrenceType.daily) return true;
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

    bool isBlockOverdue(Map rec) {
      final s = rec['nextDueDate'] as String?;
      if (s == null) return false;
      final d = DateTime.tryParse(s);
      return d != null && d.isBefore(todayStart);
    }

    int totalDue = 0;
    int doneDue  = 0;
    bool hasOverdue = false;

    for (final module in allModules) {
      if (module.checklist == null) continue;
      for (final i in module.checklist!) {
        if (!(i.isDaily || i.recurrenceType != null)) continue;
        if (!isItemDueToday(i)) continue;
        totalDue++;
        if (i.isChecked) doneDue++;
        final isStrictlyDaily = i.isDaily || i.recurrenceType == RecurrenceType.daily;
        if (!i.isChecked && !isStrictlyDaily &&
            i.nextOccurrence != null && i.nextOccurrence!.isBefore(todayStart)) {
          hasOverdue = true;
        }
      }
    }

    for (final b in allBlocks) {
      if (b.isDeleted || b.metadata?['recurrence'] == null) continue;
      final rec = b.metadata!['recurrence'] as Map;
      if (!isBlockDueToday(rec)) continue;
      totalDue++;
      if (b.isCompleted) doneDue++;
      final unit     = (rec['unit'] as String?) ?? 'days';
      final interval = ((rec['interval'] ?? 1) as num).toInt();
      final isDaily  = unit == 'days' && interval == 1;
      if (!b.isCompleted && !isDaily && isBlockOverdue(rec)) hasOverdue = true;
    }

    final progress = totalDue == 0 ? 0.0 : doneDue / totalDue;

    return GlassTile(
      onTap: () => Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => const FocusImmersionPage(blockId: 'root'),
          transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
        ),
      ),
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 82, height: 82,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(82, 82),
                        painter: ThickDonutPainter(
                          progress: progress,
                          color: _teal,
                          trackColor: Colors.white.withOpacity(0.07),
                          strokeWidth: 9.0,
                        ),
                      ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$doneDue/$totalDue',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              height: 1.0,
                            ),
                          ),
                          if (totalDue > 0)
                            const Text(
                              'fait',
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 9,
                                letterSpacing: 0.5,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  totalDue == 0 ? "Rien aujourd'hui" : 'RÃ©currence',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.5),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          if (hasOverdue)
            Positioned(
              top: 10, right: 10,
              child: Container(
                width: 20, height: 20,
                decoration: BoxDecoration(
                  color: _orange,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: _orange.withOpacity(0.45), blurRadius: 8)],
                ),
                child: const Center(
                  child: Text(
                    '!',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
