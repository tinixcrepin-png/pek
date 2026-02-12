import 'package:flutter/material.dart';
import '../services/notification_service.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class TestNotificationPage extends StatefulWidget {
  const TestNotificationPage({Key? key}) : super(key: key);

  @override
  State<TestNotificationPage> createState() => _TestNotificationPageState();
}

class _TestNotificationPageState extends State<TestNotificationPage> {
  List<PendingNotificationRequest> _pending = [];

  @override
  void initState() {
    super.initState();
    _refreshPending();
  }

  Future<void> _refreshPending() async {
    final pending = await NotificationService().listPending();
    setState(() => _pending = pending);
  }

  Future<void> _testRelative() async {
    final id = const Uuid().v4();
    await NotificationService().scheduleRelative(
      id: id,
      delay: const Duration(seconds: 30),
      title: 'Test Relatif (30s)',
      body: 'Ceci est une alarme précise (AlarmManager)',
      importance: 'urgent',
    );
    _showSnackBar('Alarme relative programmée (30s)');
    _refreshPending();
  }

  Future<void> _testAbsolute() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    
    if (time == null) return;
    
    final now = DateTime.now();
    var deadline = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    
    if (deadline.isBefore(now)) {
      deadline = deadline.add(const Duration(days: 1));
    }
    
    final id = const Uuid().v4();
    await NotificationService().scheduleAbsolute(
      id: id,
      time: deadline,
      title: 'Test Absolu',
      body: 'Ceci est une notif zonée (Native TZ)',
      importance: 'important',
    );
    
    _showSnackBar('Notif absolue programmée pour ${time.format(context)}');
    _refreshPending();
  }

  Future<void> _testJitter() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    
    if (time == null) return;
    
    final now = DateTime.now();
    var deadline = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    
    if (deadline.isBefore(now)) {
      deadline = deadline.add(const Duration(days: 1));
    }
    
    final id = const Uuid().v4();
    // Use scheduleReminder (which now maps to absolute with jitter calculation)
    await NotificationService().scheduleReminder(
      id: id,
      deadline: deadline,
      importance: 'urgent',
      title: 'Test Jitter',
      body: 'Notification avec jitter avant ${time.format(context)}',
      useJitter: true,
    );
    
    _showSnackBar('Notification avec jitter programmée (deadline: ${time.format(context)})');
    _refreshPending();
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Notifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshPending,
          ),
        ],
      ),
      body: Column(
        children: [
          // Test buttons
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ElevatedButton.icon(
                  onPressed: () async {
                    await NotificationService().showImmediateTest(
                      'Test Immédiat',
                      'Si vous voyez ceci, les notifications de base fonctionnent !',
                    );
                    _showSnackBar('Notification immédiate envoyée');
                  },
                  icon: const Icon(Icons.flash_on),
                  label: const Text('TEST IMMÉDIAT (maintenant)'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                    backgroundColor: Colors.orange,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _testRelative,
                  icon: const Icon(Icons.timer),
                  label: const Text('RELATIF: Dans 30s (AlarmManager)'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                    backgroundColor: Colors.green.shade100,
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _testAbsolute,
                  icon: const Icon(Icons.access_time),
                  label: const Text('ABSOLU: Heure Précise (Native TZ)'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                    backgroundColor: Colors.blue.shade100,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Timezone: ${DateTime.now().timeZoneName} | Offset: ${DateTime.now().timeZoneOffset}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _testJitter,
                  icon: const Icon(Icons.shuffle),
                  label: const Text('Notif avec jitter'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    await NotificationService().cancelAll();
                    _refreshPending();
                    _showSnackBar('Toutes les notifications annulées');
                  },
                  icon: const Icon(Icons.clear_all),
                  label: const Text('Annuler toutes'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                ),
              ],
            ),
          ),

          const Divider(),

          // Pending notifications list
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text(
                  'Notifications en attente',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_pending.length}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: _pending.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.notifications_off, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text(
                          'Aucune notification en attente',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _pending.length,
                    itemBuilder: (context, index) {
                      final notif = _pending[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text('${notif.id}'),
                          ),
                          title: Text(notif.title ?? 'Sans titre'),
                          subtitle: Text(notif.body ?? ''),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: () async {
                              await NotificationService()
                                  .cancel(notif.payload ?? '');
                              _refreshPending();
                              _showSnackBar('Notification annulée');
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
