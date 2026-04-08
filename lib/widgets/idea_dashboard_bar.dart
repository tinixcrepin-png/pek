import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

class IdeaDashboardBar extends StatelessWidget {
  final int pendingCount;
  final int inProgressCount;
  final int doneCount;
  final int? activeFilter;
  final ValueChanged<int?> onFilterChanged;

  const IdeaDashboardBar({
    super.key,
    required this.pendingCount,
    required this.inProgressCount,
    required this.doneCount,
    required this.activeFilter,
    required this.onFilterChanged,
  });

  int get _total => pendingCount + inProgressCount + doneCount;
  double get _doneRatio => _total == 0 ? 0.0 : doneCount / _total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          Row(
            children: [
              _StatCard(
                icon: LucideIcons.clock,
                label: 'En attente',
                count: pendingCount,
                color: Colors.grey.shade400,
                statusValue: 0,
                activeFilter: activeFilter,
                onTap: () => onFilterChanged(activeFilter == 0 ? null : 0),
              ),
              const SizedBox(width: 8),
              _StatCard(
                icon: LucideIcons.playCircle,
                label: 'En cours',
                count: inProgressCount,
                color: inProgressCount > 5 ? Colors.orange : Colors.blueAccent,
                statusValue: 1,
                activeFilter: activeFilter,
                onTap: () => onFilterChanged(activeFilter == 1 ? null : 1),
                overloadWarning: inProgressCount > 5,
              ),
              const SizedBox(width: 8),
              _StatCard(
                icon: LucideIcons.checkCircle,
                label: 'Terminées',
                count: doneCount,
                color: Colors.green,
                statusValue: 3,
                activeFilter: activeFilter,
                onTap: () => onFilterChanged(activeFilter == 3 ? null : 3),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _ProgressBar(ratio: _doneRatio, total: _total),
          if (activeFilter != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GestureDetector(
                onTap: () => onFilterChanged(null),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(LucideIcons.x, size: 13, color: Colors.white38),
                    const SizedBox(width: 5),
                    const Text(
                      'Tout afficher',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color color;
  final int statusValue;
  final int? activeFilter;
  final VoidCallback onTap;
  final bool overloadWarning;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    required this.statusValue,
    required this.activeFilter,
    required this.onTap,
    this.overloadWarning = false,
  });

  bool get _isActive => activeFilter == statusValue;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: _isActive
                ? color.withOpacity(0.15)
                : Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isActive ? color.withOpacity(0.6) : Colors.white.withOpacity(0.06),
              width: _isActive ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 13, color: color),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 9,
                        letterSpacing: 0.5,
                        color: Colors.white.withOpacity(0.4),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (overloadWarning)
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: Icon(LucideIcons.alertTriangle, size: 10, color: Colors.orange),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: overloadWarning ? Colors.orange : color,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  final double ratio;
  final int total;

  const _ProgressBar({required this.ratio, required this.total});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Progression',
              style: TextStyle(fontSize: 9, color: Colors.white.withOpacity(0.3), letterSpacing: 0.5),
            ),
            Text(
              total == 0 ? '—' : '${(ratio * 100).round()}%',
              style: TextStyle(fontSize: 9, color: Colors.white.withOpacity(0.3), letterSpacing: 0.5),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 3,
            child: LinearProgressIndicator(
              value: ratio,
              backgroundColor: Colors.white.withOpacity(0.07),
              valueColor: AlwaysStoppedAnimation<Color>(
                ratio >= 1.0 ? Colors.green : Colors.green.withOpacity(0.7),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
