import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter/services.dart';
import 'dart:math';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _exactAlarmsAllowed = false;

  // Native channel for timezone
  static const platform = MethodChannel('com.antigravity.neon_coronal/timezone');

  Future<void> initialize() async {
    if (_initialized) {
      print('[NotifService] Already initialized');
      return;
    }

    print('[NotifService] 🚀 Initializing...');

    // 1. Initialize Timezone with Native Channel
    tz.initializeTimeZones();
    try {
      final String nativeTimezone = await platform.invokeMethod('getLocalTimezone');
      print('[NotifService] 📍 Native Timezone: $nativeTimezone');
      tz.setLocalLocation(tz.getLocation(nativeTimezone));
    } catch (e) {
      print('[NotifService] ⚠️ Timezone init failed: $e, falling back to UTC');
      tz.setLocalLocation(tz.UTC);
    }

    // 2. FLN Initialization
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notifications.initialize(initSettings);

    // 3. Android Channels & Permissions
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      await _createChannels(androidPlugin);
      
      final granted = await androidPlugin.requestNotificationsPermission();
      print('[NotifService] 📢 POST_NOTIFICATIONS: $granted');
      
      _exactAlarmsAllowed =
          await androidPlugin.canScheduleExactNotifications() ?? false;
      print('[NotifService] ⏱️ Exact alarms allowed: $_exactAlarmsAllowed');
      
      if (!_exactAlarmsAllowed) {
        await androidPlugin.requestExactAlarmsPermission();
        _exactAlarmsAllowed =
            await androidPlugin.canScheduleExactNotifications() ?? false;
      }
    }

    // 4. iOS Permissions
    final iosPlugin = _notifications
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    await iosPlugin?.requestPermissions(alert: true, badge: true, sound: true);

    _initialized = true;
    print('[NotifService] ✅ Initialized successfully');
  }

  Future<void> _createChannels(AndroidFlutterLocalNotificationsPlugin plugin) async {
    await plugin.createNotificationChannel(const AndroidNotificationChannel(
      'test_channel', 'Tests',
      description: 'Notifications de test',
      importance: Importance.max));
    await plugin.createNotificationChannel(const AndroidNotificationChannel(
      'reminders_normal', 'Rappels',
      description: 'Notifications normales',
      importance: Importance.defaultImportance));
    await plugin.createNotificationChannel(const AndroidNotificationChannel(
      'reminders_important', 'Rappels Importants',
      description: 'Notifications importantes',
      importance: Importance.high));
    await plugin.createNotificationChannel(const AndroidNotificationChannel(
      'reminders_urgent', 'Rappels Urgents',
      description: 'Notifications urgentes',
      importance: Importance.max));
    print('[NotifService] 📺 Notification channels created');
  }

  // ===========================================================================
  // MODE 1: RELATIVE SCHEDULING (Simple: now + delay)
  // ===========================================================================
  Future<void> scheduleRelative({
    required String id,
    required Duration delay,
    required String title,
    required String body,
    String importance = 'normal',
  }) async {
    if (!_initialized) await initialize();
    
    final int notifId = id.hashCode;
    final scheduledTime = DateTime.now().add(delay);
    
    print('[NotifService] 🟢 Scheduling RELATIVE (+${delay.inSeconds}s) at $scheduledTime, ID: $notifId');
    
    // Convert to TZDateTime
    final scheduledDate = tz.TZDateTime.from(scheduledTime, tz.local);
    
    await _scheduleInternal(notifId, scheduledDate, title, body, importance);
  }

  // ===========================================================================
  // MODE 2: ABSOLUTE SCHEDULING (Specific time)
  // ===========================================================================
  Future<void> scheduleAbsolute({
    required String id,
    required DateTime time,
    required String title,
    required String body,
    String importance = 'normal',
  }) async {
    if (!_initialized) await initialize();

    final int notifId = id.hashCode;
    final scheduledDate = tz.TZDateTime.from(time, tz.local);
    
    print('[NotifService] 🔵 Scheduling ABSOLUTE at $scheduledDate, ID: $notifId');
    
    await _scheduleInternal(notifId, scheduledDate, title, body, importance);
  }

  Future<void> _scheduleInternal(
    int id, tz.TZDateTime scheduledDate, String title, String body, String importance
  ) async {
    final details = _createNotificationDetails(importance);
    final scheduleMode = _exactAlarmsAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    final now = tz.TZDateTime.now(tz.local);
    print('[NotifService] Current time: $now');
    print('[NotifService] Scheduled time: $scheduledDate');
    print('[NotifService] Difference: ${scheduledDate.difference(now).inSeconds}s');

    if (scheduledDate.isBefore(now)) {
      print('[NotifService] ❌ Scheduled time is in the past! Skipping.');
      return;
    }

    try {
      await _notifications.zonedSchedule(
        id,
        title,
        body,
        scheduledDate,
        details,
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: id.toString(),
      );
      print('[NotifService] ✅ Scheduled successfully (mode: $scheduleMode)');
    } catch (e) {
      print('[NotifService] ❌ Schedule failed: $e');
      rethrow;
    }
  }

  /// Legacy method for compatibility with existing code
  Future<void> scheduleReminder({
    required String id,
    required DateTime deadline,
    required String importance,
    required String title,
    required String body,
    bool useJitter = true,
  }) async {
    final targetTime = useJitter ? _calculateJitterTime(deadline) : deadline;
    await scheduleAbsolute(
      id: id,
      time: targetTime, 
      title: title, 
      body: body, 
      importance: importance
    );
  }

  /// Immediate test notification
  Future<void> showImmediateTest(String title, String body) async {
    if (!_initialized) await initialize();

    print('[NotifService] 🟠 Showing immediate test notification');

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'test_channel',
        'Tests',
        channelDescription: 'Notifications de test',
        importance: Importance.max,
        priority: Priority.max,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    try {
      await _notifications.show(999999, title, body, details);
      print('[NotifService] ✅ Immediate notification shown');
    } catch (e) {
      print('[NotifService] ❌ Failed to show immediate notification: $e');
    }
  }

  NotificationDetails _createNotificationDetails(String importance) {
    switch (importance) {
      case 'urgent':
        return const NotificationDetails(
          android: AndroidNotificationDetails('reminders_urgent', 'Rappels Urgents',
              channelDescription: 'Notifications urgentes',
              importance: Importance.max, priority: Priority.max),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        );
      case 'important':
        return const NotificationDetails(
          android: AndroidNotificationDetails('reminders_important', 'Rappels Importants',
              channelDescription: 'Notifications importantes',
              importance: Importance.high, priority: Priority.high),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        );
      default:
        return const NotificationDetails(
          android: AndroidNotificationDetails('reminders_normal', 'Rappels',
              channelDescription: 'Notifications normales',
              importance: Importance.defaultImportance, priority: Priority.defaultPriority),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        );
    }
  }

  Future<void> cancel(String id) async {
    final notificationId = id.hashCode;
    await _notifications.cancel(notificationId);
    print('[NotifService] 🗑️ Cancelled #$notificationId');
  }

  Future<void> cancelAll() async {
    await _notifications.cancelAll();
    print('[NotifService] 🗑️ Cancelled all notifications');
  }

  Future<List<PendingNotificationRequest>> listPending() async {
    final pending = await _notifications.pendingNotificationRequests();
    print('[NotifService] 📋 Pending: ${pending.length}');
    for (var p in pending) {
      print('  - ID: ${p.id}, Title: ${p.title}');
    }
    return pending;
  }

  DateTime _calculateJitterTime(DateTime deadline) {
    final now = DateTime.now();
    final earliestNotif = deadline.subtract(const Duration(minutes: 45));
    final latestNotif = deadline.subtract(const Duration(minutes: 5));

    if (latestNotif.isBefore(now)) return deadline;

    final windowSeconds = latestNotif.difference(earliestNotif).inSeconds;
    final randomSeconds = Random().nextInt(windowSeconds);
    DateTime notifTime = earliestNotif.add(Duration(seconds: randomSeconds));

    if (notifTime.isBefore(now)) notifTime = now.add(const Duration(seconds: 30));
    return _avoidInactiveHours(notifTime, deadline);
  }

  DateTime _avoidInactiveHours(DateTime notifTime, DateTime deadline) {
    final hour = notifTime.hour;
    if (hour >= 0 && hour < 7) {
      final shifted = DateTime(notifTime.year, notifTime.month, notifTime.day, 7, 0);
      if (shifted.isAfter(deadline)) return deadline;
      return shifted;
    }
    return notifTime;
  }
}
