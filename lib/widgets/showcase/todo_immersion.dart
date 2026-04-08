import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../models/block_model.dart';
import '../../services/block_service.dart';
import '../../pages/block_page.dart';

/// Page plein écran "À Faire" — tâches ponctuelles uniquement (sans récurrence).
/// Style inspiré d'IdeasImmersionPage (fond noir, cartes verre, header épuré).
class TodoImmersionPage extends StatefulWidget {
  final String blockId;
  const TodoImmersionPage({super.key, required this.blockId});

  @override
  State<TodoImmersionPage> createState() => _TodoImmersionPageState();
}

class _TodoImmersionPageState extends State<TodoImmersionPage>
    with SingleTickerProviderStateMixin {
  // Recently checked item for Undo
  String? _recentlyCheckedId;
  Timer? _undoTimer;

  static const Color _accentCyan = Color(0xFF00E5FF);

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

  void _handleCheck(BlockService service, String itemId) {
    HapticFeedback.mediumImpact();
    service.toggleChecklistItem(widget.blockId, itemId);
    setState(() => _recentlyCheckedId = itemId);
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _recentlyCheckedId = null);
    });
  }

  void _handleUndo(BlockService service) {
    if (_recentlyCheckedId != null) {
      HapticFeedback.selectionClick();
      service.toggleChecklistItem(widget.blockId, _recentlyCheckedId!);
      _undoTimer?.cancel();
      setState(() => _recentlyCheckedId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final allBlocks = blockService.getAllBlocks();

    // Get the parent block
    Block? parentBlock;
    try {
      parentBlock = allBlocks.firstWhere((b) => b.id == widget.blockId);
    } catch (_) {}

    final allItems = parentBlock?.checklist ?? [];

    // Filter: punctual tasks only (no recurrence)
    final punctual = allItems.where((i) => !(i.isDaily || i.recurrenceType != null)).toList();
    final remaining = punctual.where((i) => !i.isChecked).toList();
    final done = punctual.where((i) => i.isChecked).toList();

    final total = punctual.length;
    final doneCount = done.length;
    final progress = total == 0 ? 0.0 : doneCount / total;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // ── HEADER ──────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 20, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(LucideIcons.chevronLeft, color: Colors.white60),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  const Text(
                    'À FAIRE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const Spacer(),
                  // Open module button
                  IconButton(
                    icon: const Icon(LucideIcons.externalLink, color: Colors.white30, size: 20),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => BlockPage(blockId: widget.blockId)),
                    ),
                  ),
                ],
              ),
            ),

            // ── PROGRESS BAR ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$doneCount / $total terminé${doneCount > 1 ? 'es' : 'e'}',
                        style: const TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                      Text(
                        '${(progress * 100).round()}%',
                        style: const TextStyle(color: _accentCyan, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.white10,
                      valueColor: const AlwaysStoppedAnimation<Color>(_accentCyan),
                      minHeight: 4,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── UNDO BANNER ─────────────────────────────────────────────────
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _recentlyCheckedId != null
                  ? GestureDetector(
                      key: const ValueKey('undo_banner'),
                      onTap: () => _handleUndo(blockService),
                      child: Container(
                        margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(
                          color: _accentCyan.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _accentCyan.withOpacity(0.4)),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.undo2, color: _accentCyan, size: 16),
                            SizedBox(width: 10),
                            Text(
                              'Annuler',
                              style: TextStyle(
                                color: _accentCyan,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('no_undo')),
            ),

            // ── TASK LIST ────────────────────────────────────────────────────
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  // Section: Remaining Tasks
                  if (remaining.isEmpty && done.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(
                        child: Text(
                          'Aucune tâche ponctuelle',
                          style: TextStyle(color: Colors.white24, fontSize: 16, fontStyle: FontStyle.italic),
                        ),
                      ),
                    ),

                  if (remaining.isNotEmpty) ...[
                    _sectionHeader('À ACCOMPLIR', _accentCyan),
                    const SizedBox(height: 16),
                    ...remaining.map((item) => _TodoCard(
                          item: item,
                          onCheck: () => _handleCheck(blockService, item.id),
                          accentColor: _accentCyan,
                        )),
                    const SizedBox(height: 32),
                  ],

                  // Section: Done
                  if (done.isNotEmpty) ...[
                    _sectionHeader('TERMINÉ', Colors.white24),
                    const SizedBox(height: 16),
                    ...done.map((item) => _DoneCard(
                          item: item,
                          onUndo: () {
                            HapticFeedback.selectionClick();
                            blockService.toggleChecklistItem(widget.blockId, item.id);
                          },
                        )),
                    const SizedBox(height: 32),
                  ],
                ],
              ),
            ),

            // ── FOOTER: Open Module ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accentCyan.withOpacity(0.15),
                    foregroundColor: _accentCyan,
                    side: BorderSide(color: _accentCyan.withOpacity(0.4)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => BlockPage(blockId: widget.blockId)),
                  ),
                  icon: const Icon(LucideIcons.externalLink, size: 18),
                  label: const Text(
                    'OUVRIR LE MODULE',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 1),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }
}

// ── Task Card (remaining) ─────────────────────────────────────────────────────
class _TodoCard extends StatelessWidget {
  final ChecklistItem item;
  final VoidCallback onCheck;
  final Color accentColor;

  const _TodoCard({
    required this.item,
    required this.onCheck,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onCheck,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accentColor.withOpacity(0.2), width: 1),
        ),
        child: Row(
          children: [
            // Checkbox circle
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accentColor.withOpacity(0.1),
                border: Border.all(color: accentColor, width: 2),
              ),
            ),
            const SizedBox(width: 16),
            // Text
            Expanded(
              child: Text(
                item.text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Icon(LucideIcons.chevronRight, color: accentColor.withOpacity(0.4), size: 16),
          ],
        ),
      ),
    );
  }
}

// ── Done Card ─────────────────────────────────────────────────────────────────
class _DoneCard extends StatelessWidget {
  final ChecklistItem item;
  final VoidCallback onUndo;

  const _DoneCard({required this.item, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onUndo,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.02),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.checkCircle2, color: Colors.white24, size: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                item.text,
                style: const TextStyle(
                  color: Colors.white30,
                  fontSize: 15,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: Colors.white24,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(LucideIcons.undo2, color: Colors.white24, size: 14),
          ],
        ),
      ),
    );
  }
}
