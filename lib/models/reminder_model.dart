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
  final String? itemId; // Link to a specific ChecklistItem
  final DateTime? lastDismissedAt; // Legacy for migration
  final List<DateTime> dismissedDates; // For "Hide for today" snooze
  final DateTime createdAt;

  Reminder({
    required this.id,
    required this.importance,
    this.date,
    this.time,
    this.scheduledAt,
    this.isCompleted = false,
    this.itemId,
    this.lastDismissedAt,
    List<DateTime>? dismissedDates,
    DateTime? createdAt,
  }) : dismissedDates = dismissedDates ?? [],
       createdAt = createdAt ?? DateTime.now();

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
    String? itemId,
    DateTime? lastDismissedAt,
    List<DateTime>? dismissedDates,
    DateTime? createdAt,
  }) {
    return Reminder(
      id: id ?? this.id,
      importance: importance ?? this.importance,
      date: date ?? this.date,
      time: time ?? this.time,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      isCompleted: isCompleted ?? this.isCompleted,
      itemId: itemId ?? this.itemId,
      lastDismissedAt: lastDismissedAt ?? this.lastDismissedAt,
      dismissedDates: dismissedDates ?? this.dismissedDates,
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
      'itemId': itemId,
      'lastDismissedAt': lastDismissedAt?.toIso8601String(),
      'dismissedDates': dismissedDates.map((d) => d.toIso8601String()).toList(),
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
      itemId: json['itemId'] as String?,
      lastDismissedAt: json['lastDismissedAt'] != null
          ? DateTime.parse(json['lastDismissedAt'] as String)
          : null,
      dismissedDates: (json['dismissedDates'] as List?)
          ?.map((d) => DateTime.parse(d as String))
          .toList(),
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

  /// NEW: Dynamic Fibonacci Appearance Calculator
  static List<DateTime> getScheduledAppearanceDates(DateTime targetDate, ReminderImportance importance) {
    List<DateTime> dates = [];
    DateTime targetDay = DateTime(targetDate.year, targetDate.month, targetDate.day);
    DateTime today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

    // Security: If target is already past, just show today (as late/sticky)
    if (targetDay.isBefore(today)) {
      return [today];
    }

    // Total days between today and target
    int maxDays = targetDay.difference(today).inDays;

    // Always include Day J
    dates.add(targetDay);

    // Fibonacci sequence start (a, b)
    int a = 1;
    int b = 2;

    // URGENT Rule: Daily harassment for the last 4 days
    if (importance == ReminderImportance.urgent) {
      for (int i = 1; i <= 4; i++) {
        if (i <= maxDays) dates.add(targetDay.subtract(Duration(days: i)));
      }
      // Advance Fibonacci to resume after these 4 days (a=5, b=8)
      a = 5; 
      b = 8;
    }

    int fib = a;
    int index = 0;

    // Dynamic Loop: Stops exactly when reaching "today"
    while (fib <= maxDays) {
      if (importance == ReminderImportance.normal) {
        // NORMAL: Skip every other Fibonacci number to be less intrusive
        // Ex: 1, 3, 8, 21, 55...
        if (index % 2 == 0) {
          dates.add(targetDay.subtract(Duration(days: fib)));
        }
      } 
      else if (importance == ReminderImportance.important || importance == ReminderImportance.urgent) {
        // IMPORTANT / URGENT (suite): Full Fibonacci sequence
        // Ex: 1, 2, 3, 5, 8, 13, 21, 34...
        final candidate = targetDay.subtract(Duration(days: fib));
        if (!dates.any((d) => d.isAtSameMomentAs(candidate))) {
           dates.add(candidate);
        }
      }

      // Calculate next Fibonacci
      int next = a + b;
      a = b;
      b = next;
      fib = a;
      index++;
    }

    // DOUBLE SECURITY: Remove any dates generated in the past
    dates.removeWhere((date) => date.isBefore(today));

    // Sort chronologically and deduplicate
    dates.sort();
    return dates.map((d) => DateTime(d.year, d.month, d.day)).toSet().toList();
  }
}
