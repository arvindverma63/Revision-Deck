import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/schedule_model.dart';
import 'api_service.dart';

/// Local deck reminders, foreground/background chat alerts, and tab unread badges.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _reminderIdBase = 1000;
  static const _lastDmKey = 'chat_last_dm_id';
  static const _lastGroupMsgKey = 'chat_last_group_msg_id';
  static const openNotificationsPayload = 'notifications';

  static const chatChannelId = 'chat_messages';

  /// Set while viewing a specific group ('group_<id>') or DM ('dm_<uid>') to suppress alerts for it.
  static String? activeChatKey;

  final _plugin = FlutterLocalNotificationsPlugin();
  final ValueNotifier<int> unread = ValueNotifier<int>(0);
  final ValueNotifier<int> groupsUnread = ValueNotifier<int>(0);
  final ValueNotifier<int> partnersUnread = ValueNotifier<int>(0);
  final _taps = StreamController<String?>.broadcast();

  bool _ready = false;
  bool _pushRegistered = false;
  bool _syncingChat = false;
  int _lastIncomingRequests = 0;

  /// Payload of the notification that launched the app (consumed once by HomeScreen).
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
    final androidImpl =
        _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.createNotificationChannel(const AndroidNotificationChannel(
      chatChannelId,
      'Chat messages',
      description: 'Notifications for group messages, study partner DMs, and requests',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    ));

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

  static const _chatDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      chatChannelId,
      'Chat messages',
      channelDescription: 'Notifications for group messages, study partner DMs, and requests',
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
    ),
  );

  Future<void> showChatNotification({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (!supported) return;
    await init();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _chatDetails,
      payload: payload,
    );
  }

  /// Requests Android notification permission and registers the device FCM token on the backend.
  Future<void> registerPush(ApiService api) async {
    if (kIsWeb || _pushRegistered) return;
    _pushRegistered = true;
    try {
      await requestPermission();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await api.post('/users/fcm-token', {'fcm_token': token});
      }
      messaging.onTokenRefresh.listen((next) async {
        if (next.isNotEmpty) {
          try {
            await api.post('/users/fcm-token', {'fcm_token': next});
          } catch (_) {}
        }
      });
    } catch (_) {}
  }

  /// Polls new incoming DMs, group messages, and partner requests to trigger local alerts & badges.
  Future<void> syncChatUpdates(ApiService api) async {
    if (_syncingChat || ApiService.currentUid == null) return;
    _syncingChat = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedDm = prefs.getInt(_lastDmKey);
      final storedGrp = prefs.getInt(_lastGroupMsgKey);
      final isInit = storedDm == null || storedGrp == null;

      final res = await api.get('/chat/updates', params: {
        if (isInit) 'init': '1' else ...{
          'after_dm_id': storedDm,
          'after_group_id': storedGrp,
        },
      });
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      final latestDm = (data['latest_dm_id'] as num?)?.toInt() ?? (storedDm ?? 0);
      final latestGrp = (data['latest_group_msg_id'] as num?)?.toInt() ?? (storedGrp ?? 0);
      final incomingReqs = (data['incoming_requests'] as num?)?.toInt() ?? 0;

      await prefs.setInt(_lastDmKey, latestDm);
      await prefs.setInt(_lastGroupMsgKey, latestGrp);

      if (isInit) {
        _lastIncomingRequests = incomingReqs;
        if (incomingReqs > 0 && partnersUnread.value == 0) {
          partnersUnread.value = incomingReqs;
        }
        return;
      }

      if (incomingReqs > _lastIncomingRequests) {
        partnersUnread.value += (incomingReqs - _lastIncomingRequests);
        await showChatNotification(
          id: 29999,
          title: 'New study partner request',
          body: 'Someone wants to connect with you on RevisionDeck',
          payload: jsonEncode({'type': 'partners_tab'}),
        );
      }
      _lastIncomingRequests = incomingReqs;

      final dms = (data['dms'] as List?) ?? const [];
      for (final raw in dms) {
        final dm = Map<String, dynamic>.from(raw as Map);
        final senderId = (dm['sender_id'] ?? '').toString();
        if (senderId.isEmpty || activeChatKey == 'dm_$senderId') continue;

        partnersUnread.value += 1;
        await showChatNotification(
          id: 20000 + (senderId.hashCode.abs() % 9000),
          title: (dm['sender_name'] ?? 'Study partner').toString(),
          body: (dm['message'] ?? 'New message').toString(),
          payload: jsonEncode({
            'type': 'dm',
            'user': {
              'id': senderId,
              'name': dm['sender_name'] ?? 'Student',
              'avatar_url': dm['sender_avatar'],
              'phone': '',
              'exam': dm['sender_exam'] ?? '',
              'level': dm['sender_level'] ?? 'beginner',
            },
          }),
        );
      }

      final grpMsgs = (data['group_messages'] as List?) ?? const [];
      for (final raw in grpMsgs) {
        final gm = Map<String, dynamic>.from(raw as Map);
        final gid = (gm['group_id'] as num?)?.toInt() ?? 0;
        if (gid <= 0 || activeChatKey == 'group_$gid') continue;

        groupsUnread.value += 1;
        await showChatNotification(
          id: 30000 + (gid % 9000),
          title: (gm['group_name'] ?? 'Study group').toString(),
          body: '${gm['user_name'] ?? 'Member'}: ${gm['message'] ?? ''}',
          payload: jsonEncode({
            'type': 'group',
            'group': {
              'id': gid,
              'name': gm['group_name'] ?? 'Study group',
              'exam': gm['group_exam'] ?? '',
              'creator_id': gm['group_creator_id'] ?? '',
              'avatar_url': gm['group_avatar'],
              'invite_code': gm['group_invite_code'] ?? '',
              'streak': gm['group_streak'] ?? 0,
              'member_count': gm['group_member_count'] ?? 1,
            },
          }),
        );
      }
    } catch (_) {
    } finally {
      _syncingChat = false;
    }
  }

  void clearGroupsUnread() => groupsUnread.value = 0;
  void clearPartnersUnread() => partnersUnread.value = 0;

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
