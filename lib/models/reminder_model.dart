import 'dart:math';

enum ReminderImportance {
  normal,
  important,
  urgent;

  String get label {
    switch (this) {
      case ReminderImportance.normal:
        return 'Normal';
      case ReminderImportance.important:
        return 'Important';
      case ReminderImportance.urgent:
        return 'Urgent';
    }
  }

  String get icon {
    switch (this) {
      case ReminderImportance.normal:
        return '🔔';
      case ReminderImportance.important:
        return '⚠️';
      case ReminderImportance.urgent:
        return '🚨';
    }
  }
}

class Reminder {
  final String id;
  final ReminderImportance importance;
  final DateTime? date;
  final String? time; // Stored as "HH:mm" for simplicity
  final DateTime? scheduledAt;
  final bool isCompleted;
  final DateTime createdAt;

  Reminder({
    required this.id,
    required this.importance,
    this.date,
    this.time,
    this.scheduledAt,
    this.isCompleted = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  // Jitter configuration (minutes)
  static const Map<ReminderImportance, int> jitterRange = {
    ReminderImportance.normal: 10,
    ReminderImportance.important: 7,
    ReminderImportance.urgent: 3,
  };

  // Default time windows for date-only reminders (in minutes from midnight)
  static const Map<ReminderImportance, (int, int)> timeWindows = {
    ReminderImportance.normal: (9 * 60 + 30, 11 * 60 + 45), // 09:30-11:45
    ReminderImportance.important: (8 * 60 + 30, 10 * 60 + 30), // 08:30-10:30
    ReminderImportance.urgent: (7 * 60 + 30, 9 * 60), // 07:30-09:00
  };

  Reminder copyWith({
    String? id,
    ReminderImportance? importance,
    DateTime? date,
    String? time,
    DateTime? scheduledAt,
    bool? isCompleted,
    DateTime? createdAt,
  }) {
    return Reminder(
      id: id ?? this.id,
      importance: importance ?? this.importance,
      date: date ?? this.date,
      time: time ?? this.time,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'importance': importance.name,
      'date': date?.toIso8601String(),
      'time': time,
      'scheduledAt': scheduledAt?.toIso8601String(),
      'isCompleted': isCompleted,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory Reminder.fromJson(Map<String, dynamic> json) {
    return Reminder(
      id: json['id'] as String,
      importance: ReminderImportance.values.firstWhere(
        (e) => e.name == json['importance'],
      ),
      date: json['date'] != null ? DateTime.parse(json['date'] as String) : null,
      time: json['time'] as String?,
      scheduledAt: json['scheduledAt'] != null
          ? DateTime.parse(json['scheduledAt'] as String)
          : null,
      isCompleted: json['isCompleted'] as bool? ?? false,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
    );
  }

  /// Calculate scheduled time with jitter
  static DateTime calculateScheduledTime(Reminder reminder) {
    final random = Random();
    DateTime baseTime;

    // 1. Determine base time
    if (reminder.date != null && reminder.time != null) {
      // Date + Time provided
      final timeParts = reminder.time!.split(':');
      baseTime = DateTime(
        reminder.date!.year,
        reminder.date!.month,
        reminder.date!.day,
        int.parse(timeParts[0]),
        int.parse(timeParts[1]),
      );
    } else if (reminder.date != null) {
      // Date only - pick random time in window
      final window = timeWindows[reminder.importance]!;
      final randomMinutes = window.$1 + random.nextInt(window.$2 - window.$1);
      final hours = randomMinutes ~/ 60;
      final minutes = randomMinutes % 60;
      
      baseTime = DateTime(
        reminder.date!.year,
        reminder.date!.month,
        reminder.date!.day,
        hours,
        minutes,
      );
    } else if (reminder.time != null) {
      // Time only - use today or tomorrow
      final timeParts = reminder.time!.split(':');
      final now = DateTime.now();
      baseTime = DateTime(
        now.year,
        now.month,
        now.day,
        int.parse(timeParts[0]),
        int.parse(timeParts[1]),
      );
      
      // If in the past, use tomorrow
      if (baseTime.isBefore(now)) {
        baseTime = baseTime.add(const Duration(days: 1));
      }
    } else {
      // No date or time - shouldn't happen, but default to 1 hour from now
      baseTime = DateTime.now().add(const Duration(hours: 1));
    }

    // 2. Apply jitter (ONLY POSITIVE to avoid past times)
    final jitterMax = jitterRange[reminder.importance]!;
    final jitterMinutes = random.nextInt(jitterMax + 1); // 0 to jitterMax (no negative)
    final scheduledTime = baseTime.add(Duration(minutes: jitterMinutes));

    // 3. Safety check: Ensure we don't schedule in the past
    final now = DateTime.now();
    if (scheduledTime.isBefore(now)) {
      // If still in past, schedule for now + 10 seconds
      return now.add(const Duration(seconds: 10));
    }

    return scheduledTime;
  }
}
