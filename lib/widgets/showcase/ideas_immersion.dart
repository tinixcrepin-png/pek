import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../models/block_model.dart';
import '../../models/reminder_model.dart';
import '../../services/block_service.dart';
import '../../utils/time_format_utils.dart';
import '../../pages/block_page.dart';
import '../../widgets/modules/reminder_config_sheet.dart';

class IdeasImmersionPage extends StatefulWidget {
  final String blockId;

  const IdeasImmersionPage({super.key, required this.blockId});

  @override
  State<IdeasImmersionPage> createState() => _IdeasImmersionPageState();
}

class _IdeasImmersionPageState extends State<IdeasImmersionPage> {
  // 0 = Tout, 1 = En cours, 2 = En attente
  int _filterIndex = 0;
  List<Block> _currentSample = [];
  bool _isInit = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInit) {
      _reshuffle();
      _isInit = false;
    }
  }

  void _reshuffle() {
    final blockService = context.read<BlockService>();
    final allBlocks = blockService.getAllBlocks();
    final parentBlock = allBlocks.firstWhere((b) => b.id == widget.blockId, orElse: () => Block(id: 'err', content: '', type: BlockType.note, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now()));
    
    // Get all children
    List<Block> candidates = parentBlock.childrenIds
        .map((id) => allBlocks.firstWhere((b) => b.id == id, orElse: () => Block(id: 'x', content: '', type: BlockType.note, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now())))
        .where((b) => b.id != 'x' && !b.isDeleted)
        .toList();

    // Filter
    if (_filterIndex == 1) { // En cours
      candidates = candidates.where((b) => b.ideaStatus == 1).toList();
    } else if (_filterIndex == 2) { // En attente
      candidates = candidates.where((b) => b.ideaStatus == 0).toList();
    }

    // LIFO Pinning: separate pinned from others
    final pinned = candidates.where((b) => b.pinnedAt != null).toList()
      ..sort((a, b) => b.pinnedAt!.compareTo(a.pinnedAt!)); // Most recently pinned first
    final unpinned = candidates.where((b) => b.pinnedAt == null).toList();
    
    // Shuffle unpinned items, then prepend pinned ones (pinned always visible)
    final r = Random();
    unpinned.shuffle(r);
    
    final allSorted = [...pinned, ...unpinned];
    setState(() {
      // Show pinned + 3 unpinned (or enough to fill 3 total)
      _currentSample = allSorted.take(3).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // HEADER
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Row(
                children: [
                   IconButton(
                      icon: const Icon(LucideIcons.chevronLeft, color: Colors.white70),
                      onPressed: () => Navigator.of(context).pop(),
                   ),
                   const Spacer(),
                   const Text("GÉNÉRATEUR", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 2)),
                   const Spacer(),
                   const SizedBox(width: 48), // Balance for back button
                ],
              ),
            ),

            // FILTERS
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                   _buildFilterChip(0, "TOUT", Colors.amberAccent),
                   const SizedBox(width: 12),
                   _buildFilterChip(1, "EN COURS", Colors.blueAccent),
                   const SizedBox(width: 12),
                   _buildFilterChip(2, "EN ATTENTE", Colors.greenAccent),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // STREAM (The List)
            Expanded(
              child: _currentSample.isEmpty
                 ? Center(child: Text("Aucune idée trouvée", style: TextStyle(color: Colors.white30)))
                 : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: _currentSample.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 16),
                    itemBuilder: (ctx, index) {
                       return GlassIdeaCard(block: _currentSample[index]);
                    },
                 ),
            ),

            // FOOTER actions
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  // Shuffle Button
                  GestureDetector(
                    onTap: _reshuffle,
                    child: Container(
                       width: 60, height: 60,
                       decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.1),
                          border: Border.all(color: Colors.white24),
                       ),
                       child: const Icon(LucideIcons.dices, color: Colors.amberAccent, size: 28),
                    ),
                  ),
                  const SizedBox(height: 24),
                  
                  // Open Module Button
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                       style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amberAccent,
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          elevation: 0,
                       ),
                       onPressed: () {
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: widget.blockId)));
                       },
                       child: const Text("OUVRIR LE MODULE", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1)),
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

  Widget _buildFilterChip(int index, String label, Color color) {
     final isSelected = _filterIndex == index;
     return GestureDetector(
        onTap: () {
           setState(() {
              _filterIndex = index;
           });
           _reshuffle();
        },
        child: Container(
           padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
           decoration: BoxDecoration(
              color: isSelected ? color.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                 color: isSelected ? color : Colors.white12,
                 width: 1.5,
              ),
           ),
           child: Text(
              label,
              style: TextStyle(
                 color: isSelected ? color : Colors.white38,
                 fontSize: 12,
                 fontWeight: FontWeight.bold,
              ),
           ),
        ),
     );
  }
}

class GlassIdeaCard extends StatefulWidget {
  final Block block;
  const GlassIdeaCard({super.key, required this.block});

  @override
  State<GlassIdeaCard> createState() => _GlassIdeaCardState();
}

class _GlassIdeaCardState extends State<GlassIdeaCard> {
  @override
  Widget build(BuildContext context) {
    final statusColor = widget.block.ideaStatus == 1 ? Colors.blueAccent : (widget.block.ideaStatus == 0 ? Colors.greenAccent : Colors.green);
    
    // Parse title vs content
    // Typically first line is title
    // But since content is delta json, we'll just extract plain text
    // Simulating "Label" / "Title" / "Extract"
    
    // For simplicity, let's assume raw text extraction for now
    String rawText = widget.block.content;
    try {
       // Quick raw text cleaner if json like structure
       if (rawText.startsWith('[')) {
          rawText = rawText.replaceAll(RegExp(r'\[?\{"insert":"'), '').replaceAll(RegExp(r'\\n"?\}?\]?'), '');
       }
    } catch (_) {}
    
    final lines = rawText.split('\n');
    final title = lines.isNotEmpty ? lines.first : "Idée sans titre";
    final extract = lines.length > 1 ? lines.sublist(1).join('\n') : "";

    return GestureDetector(
      onTap: () {
         Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: widget.block.id)));
      },
      onLongPress: () {
         HapticFeedback.mediumImpact();
         _showIdeaMenu(context);
      },
       child: AnimatedContainer(
         duration: const Duration(milliseconds: 300),
         curve: Curves.easeOutExpo,
         padding: const EdgeInsets.all(20),
         decoration: BoxDecoration(
            color: widget.block.pinnedAt != null
                ? Colors.amber.withValues(alpha: 0.04) // Subtle golden tint for pinned
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
               color: widget.block.pinnedAt != null
                   ? Colors.amber.withValues(alpha: 0.3) // Amber border when pinned
                   : statusColor.withValues(alpha: 0.3),
               width: 1,
            ),
         ),
         child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
               // Label row with optional pin icon
               Row(
                 children: [
                   Text(
                     widget.block.ideaStatus == 1 ? "EN COURS" : "EN ATTENTE",
                     style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                   ),
                   const Spacer(),
                   if (widget.block.pinnedAt != null)
                     const Icon(LucideIcons.pin, size: 14, color: Colors.amber),
                 ],
               ),
               const SizedBox(height: 8),
               
               // Title
               Text(
                  title,
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
               ),
               
               // Extract (visible if short)
               if (extract.isNotEmpty)
                  Padding(
                     padding: const EdgeInsets.only(top: 12.0),
                     child: Text(
                        extract,
                        style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                     ),
                  ),

               // Open Indicator
               Padding(
                  padding: const EdgeInsets.only(top: 16.0),
                  child: Align(
                     alignment: Alignment.centerRight,
                     child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                           Text("OUVRIR", style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
                           const SizedBox(width: 4),
                           Icon(LucideIcons.arrowRight, color: statusColor, size: 14),
                        ],
                     ),
                  ),
               )
            ],
         ),
      ),
    );
  }

  void _showIdeaMenu(BuildContext context) {
    final blockService = context.read<BlockService>();
    final reminders = blockService.getReminders(widget.block.id);
    final existingReminder = reminders.cast<Reminder?>().firstWhere(
      (r) => r != null && !r.isCompleted,
      orElse: () => null,
    );
    final hasReminder = existingReminder != null;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Reminder
            ListTile(
              leading: Icon(
                LucideIcons.bell,
                color: hasReminder ? Colors.blueAccent : Colors.white54,
              ),
              title: Text(
                hasReminder ? 'Modifier le rappel' : 'Ajouter un rappel',
                style: const TextStyle(color: Colors.white),
              ),
              subtitle: hasReminder
                  ? Text('${existingReminder.importance.icon} ${existingReminder.importance.label}',
                      style: const TextStyle(fontSize: 12, color: Colors.white54))
                  : null,
              onTap: () {
                Navigator.pop(sheetCtx);
                ReminderConfigSheet.show(
                  context,
                  existingReminder: existingReminder,
                  onSave: (reminder) {
                    if (hasReminder) {
                      blockService.removeReminder(widget.block.id, existingReminder.id);
                    }
                    blockService.addReminder(widget.block.id, reminder);
                  },
                  onDelete: hasReminder
                      ? () => blockService.removeReminder(widget.block.id, existingReminder.id)
                      : null,
                );
              },
            ),
            // Pin / Unpin
            ListTile(
              leading: Icon(
                widget.block.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin,
                color: Colors.amber,
              ),
              title: Text(
                widget.block.pinnedAt != null ? 'Désépingler' : 'Épingler en haut',
                style: const TextStyle(color: Colors.amber),
              ),
              onTap: () {
                if (widget.block.pinnedAt != null) {
                  blockService.updateBlock(widget.block.copyWith(clearPin: true));
                } else {
                  blockService.updateBlock(widget.block.copyWith(pinnedAt: DateTime.now()));
                }
                Navigator.pop(sheetCtx);
              },
            ),
            // Status toggle
            ListTile(
              leading: Icon(
                widget.block.ideaStatus == 1 ? LucideIcons.pause : LucideIcons.play,
                color: Colors.white54,
              ),
              title: Text(
                widget.block.ideaStatus == 1 ? 'Mettre en attente' : 'Marquer en cours',
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                final newStatus = widget.block.ideaStatus == 1 ? 0 : 1;
                final updated = widget.block.copyWith(ideaStatus: newStatus);
                blockService.updateBlock(updated);
                Navigator.pop(sheetCtx);
              },
            ),
            // Delete
            ListTile(
              leading: const Icon(LucideIcons.trash2, color: Colors.redAccent),
              title: const Text('Supprimer', style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                blockService.moveToTrash(widget.block.id);
                Navigator.pop(sheetCtx);
              },
            ),
          ],
        ),
      ),
    );
  }
}
