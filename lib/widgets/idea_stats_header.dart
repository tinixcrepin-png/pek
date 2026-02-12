import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

class IdeaStatsHeader extends StatelessWidget {
  final int waitingCount;
  final int activeCount;
  final int doneCount;

  const IdeaStatsHeader({
    super.key,
    required this.waitingCount,
    required this.activeCount,
    required this.doneCount,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = isDark ? Colors.grey.shade800 : Colors.grey.shade300;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey.shade900.withOpacity(0.5) : Colors.grey.shade50.withOpacity(0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dividerColor.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatItem(context, waitingCount, "En attente", LucideIcons.clock, Colors.grey),
          _buildVerticalDivider(dividerColor),
          _buildStatItem(context, activeCount, "En cours", LucideIcons.playCircle, Colors.blue),
          _buildVerticalDivider(dividerColor),
          _buildStatItem(context, doneCount, "Terminées", LucideIcons.checkCircle2, Colors.green),
        ],
      ),
    );
  }

  Widget _buildVerticalDivider(Color color) {
    return Container(
      height: 24,
      width: 1,
      color: color,
    );
  }

  Widget _buildStatItem(BuildContext context, int count, String label, IconData icon, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color.withOpacity(0.8)),
            const SizedBox(width: 6),
            Text(
              count.toString(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.grey.shade500 : Colors.grey.shade500,
          ),
        ),
      ],
    );
  }
}
