import 'package:flutter/material.dart';

class AgendaEvent {
  final String title;
  final DateTime date;
  final String type; // 'rdv', 'dette', 'creance', 'rappel'
  final Color color; // Accent color
  final dynamic originalObject; // For navigation (Block or other)
  final String? blockId; // Convenience ID for navigation
  final Map<String, dynamic>? metadata;

  AgendaEvent({
    required this.title,
    required this.date,
    required this.type,
    required this.color,
    this.originalObject,
    this.blockId,
    this.metadata,
  });

  // Calculate time until event for the Hero
  String get timeUntil {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final eventDay = DateTime(date.year, date.month, date.day);
    final diff = eventDay.difference(today).inDays;

    if (diff < 0) return "RETARD";
    if (diff == 0) {
      final hourDiff = date.difference(now).inHours;
      if (hourDiff > 0) return "${hourDiff}h";
      return "Maintenant";
    }
    if (diff == 1) return "Demain";
    if (diff < 30) return "$diff Jours";
    if (diff < 365) return "${(diff / 30).floor()} Moims";
    return "${(diff / 365).floor()} Ans";
  }

  IconData get icon {
    if (type.startsWith('rappel_')) {
      switch (type) {
        case 'rappel_liste': return Icons.checklist;
        case 'rappel_idee': return Icons.lightbulb_outline;
        case 'rappel_alerte': return Icons.notifications_active;
        default: return Icons.notifications;
      }
    }
    switch (type) {
      case 'rdv':
        return Icons.calendar_today;
      case 'dette':
        return Icons.arrow_upward;
      case 'creance':
        return Icons.arrow_downward;
      case 'rappel':
        return Icons.notifications;
      default:
        return Icons.event;
    }
  }
}
