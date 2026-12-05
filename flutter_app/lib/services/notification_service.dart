import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/schedule_model.dart';
import 'api_service.dart';

/// Local reminders for scheduled decks + the unread badge shared across screens.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _reminderIdBase = 1000;
  static const openNotificationsPayload = 'notifications';

  final _plugin = FlutterLocalNotificationsPlugin();
  final ValueNotifier<int> unread = ValueNotifier<int>(0);
  final _taps = StreamController<String?>.broadcast();
  bool _ready = false;

  /// Payload of the notification that launched the app (consumed once by the home screen).
  String? launchPayload;

  Stream<String?> get taps => _taps.stream;
  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android);

  Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: (r) => _taps.add(r.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      launchPayload = launch!.notificationResponse?.payload ?? openNotificationsPayload;
    }
    _ready = true;
  }

  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    final granted = await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    return granted ?? false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'deck_reminders',
      'Deck reminders',
      channelDescription: 'Reminders to practise your scheduled AI decks',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  Future<void> scheduleReminder(DeckSchedule s) async {
    if (!supported) return;
    await init();
    final next = nextOccurrence(hour: s.hour, minute: s.minute, weekday: s.frequency == 'weekly' ? s.weekday : null);
    await _plugin.zonedSchedule(
      id: _reminderIdBase + s.id,
      scheduledDate: tz.TZDateTime.from(next, tz.local),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: s.frequency == 'weekly' ? 'Your weekly deck is ready 📚' : 'Time for your daily deck 📚',
      body: '${s.quantity} ${kDeckLevels[s.level]?.toLowerCase() ?? ''} cards on ${s.topic}. Tap to practise.',
      payload: openNotificationsPayload,
      matchDateTimeComponents:
          s.frequency == 'weekly' ? DateTimeComponents.dayOfWeekAndTime : DateTimeComponents.time,
    );
  }

  Future<void> cancelReminder(int scheduleId) async {
    if (!supported) return;
    await init();
    await _plugin.cancel(id: _reminderIdBase + scheduleId);
  }

  /// Re-creates device reminders from the server list (handles reinstalls and other devices).
  Future<void> syncReminders(List<DeckSchedule> schedules) async {
    if (!supported) return;
    await init();
    await _plugin.cancelAllPendingNotifications();
    for (final s in schedules.where((s) => s.active)) {
      await scheduleReminder(s);
    }
  }

  /// Catch-up generation for due schedules, then refreshes reminders and the unread badge.
  Future<int> runDueAndRefresh(ApiService api) async {
    var generated = 0;
    try {
      final res = await api.post('/schedules/run-due', {});
      generated = (res.data['data']['generated'] as num?)?.toInt() ?? 0;
    } catch (_) {}
    try {
      final res = await api.get('/schedules/list');
      final list = (res.data['data'] as List)
          .map((j) => DeckSchedule.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
      await syncReminders(list);
    } catch (_) {}
    await refreshUnread(api);
    return generated;
  }

  Future<void> refreshUnread(ApiService api) async {
    try {
      final res = await api.get('/notifications/unread-count');
      unread.value = (res.data['data']['unread'] as num?)?.toInt() ?? 0;
    } catch (_) {}
  }
}
