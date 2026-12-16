import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/group_model.dart';
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../../services/app_update_service.dart';
import '../../services/notification_service.dart';
import '../../services/progress_service.dart';
import '../../widgets/daily_quiz_prompt.dart';
import '../../widgets/tg_bottom_nav.dart';
import '../ai/ai_generator_screen.dart';
import '../decks/decks_screen.dart';
import '../groups/group_chat_screen.dart';
import '../groups/groups_screen.dart';
import '../matching/direct_chat_screen.dart';
import '../matching/match_screen.dart';
import '../notifications/notifications_screen.dart';
import '../threads/post_detail_screen.dart';
import '../threads/threads_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  final _decksNavKey = GlobalKey<NavigatorState>();
  final _decksCanPop = ValueNotifier<bool>(false);
  late final _decksNavObserver = _NestedCanPopObserver(_decksCanPop);
  StreamSubscription<String?>? _tapSub;
  StreamSubscription<RemoteMessage>? _fcmTapSub;
  Timer? _chatSyncTimer;
  late final AppLifecycleListener _lifecycle;

  late final List<Widget> _pages = [
    Navigator(
      key: _decksNavKey,
      observers: [_decksNavObserver],
      onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => const DecksScreen()),
    ),
    const GroupsScreen(),
    const MatchScreen(),
    const ThreadsScreen(),
    const AiGeneratorScreen(),
  ];

  @override
  void initState() {
    super.initState();
    final svc = NotificationService.instance;
    _tapSub = svc.taps.listen(_handleNotificationPayload);
    if (!kIsWeb) {
      _fcmTapSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handleRemoteTap(msg.data));
      FirebaseMessaging.instance.getInitialMessage().then((msg) {
        if (msg != null) _handleRemoteTap(msg.data);
      });
    }
    _lifecycle = AppLifecycleListener(onResume: _catchUp);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (svc.launchPayload != null) {
        final p = svc.launchPayload;
        svc.launchPayload = null;
        _handleNotificationPayload(p);
      }
      _initPushAndSync();
      _catchUp();
      AppUpdateService.checkAndPrompt(context);
      ProgressService.instance.load();
      // Give the update check and first-run hints a moment, then invite to today's quiz (once a day).
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (mounted && _index == 0) maybeShowDailyQuizPrompt(context);
      });
    });
  }

  Future<void> _initPushAndSync() async {
    if (!mounted) return;
    final api = context.read<ApiService>();
    final svc = NotificationService.instance;
    await svc.registerPush(api);
    await svc.syncChatUpdates(api);
    _chatSyncTimer?.cancel();
    // Every request costs a DB connection on shared hosting; poll gently and never in the background.
    // (_catchUp also syncs as soon as the app returns to the foreground.)
    _chatSyncTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (mounted && (state == null || state == AppLifecycleState.resumed)) svc.syncChatUpdates(api);
    });
  }

  /// Generates any due scheduled decks, checks chat alerts, and refreshes badges.
  Future<void> _catchUp() async {
    final api = context.read<ApiService>();
    final svc = NotificationService.instance;
    svc.syncChatUpdates(api);
    final generated = await svc.runDueAndRefresh(api);
    if (!mounted || generated == 0) return;
    ApiService.decksChanged.value++;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(generated == 1 ? 'Your scheduled deck is ready' : '$generated scheduled decks are ready'),
      action: SnackBarAction(label: 'View', onPressed: _openNotifications),
    ));
  }

  void _handleRemoteTap(Map<String, dynamic> data) {
    if (!mounted) return;
    final type = data['type']?.toString();
    if (type == 'direct_chat') {
      final senderId = (data['sender_id'] ?? '').toString();
      if (senderId.isNotEmpty) {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => DirectChatScreen(
            peer: UserModel(
              id: senderId,
              name: (data['user_name'] ?? 'Student').toString(),
              avatarUrl: (data['user_avatar'] ?? '').toString().trim().isEmpty
                  ? null
                  : data['user_avatar'].toString(),
              phone: '',
              exam: '',
            ),
          ),
        ));
      }
    } else if (type == 'group_chat') {
      setState(() => _index = 1);
    } else if (type == 'post_comment') {
      final postId = int.tryParse('${data['post_id'] ?? ''}');
      if (postId != null && postId > 0) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostDetailScreen(postId: postId)));
      } else {
        setState(() => _index = 3);
      }
    }
  }

  void _handleNotificationPayload(String? payload) {
    if (!mounted) return;
    if (payload == null || payload == NotificationService.openNotificationsPayload) {
      _openNotifications();
      return;
    }
    try {
      final map = jsonDecode(payload);
      if (map is! Map) {
        _openNotifications();
        return;
      }
      final type = map['type']?.toString();
      if (type == 'dm' && map['user'] is Map) {
        final peer = UserModel.fromJson(Map<String, dynamic>.from(map['user'] as Map));
        NotificationService.instance.clearPartnersUnread();
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => DirectChatScreen(peer: peer)));
      } else if (type == 'group' && map['group'] is Map) {
        final group = GroupModel.fromJson(Map<String, dynamic>.from(map['group'] as Map));
        NotificationService.instance.clearGroupsUnread();
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => GroupChatScreen(group: group)));
      } else if (type == 'partners_tab') {
        NotificationService.instance.clearPartnersUnread();
        setState(() => _index = 2);
      } else {
        _openNotifications();
      }
    } catch (_) {
      _openNotifications();
    }
  }

  void _openNotifications() {
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  @override
  void dispose() {
    _chatSyncTimer?.cancel();
    _tapSub?.cancel();
    _fcmTapSub?.cancel();
    _lifecycle.dispose();
    _decksCanPop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final svc = NotificationService.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: _decksCanPop,
      builder: (_, decksCanPop, child) => PopScope(
        canPop: !(_index == 0 && decksCanPop),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_index == 0 && (_decksNavKey.currentState?.canPop() ?? false)) {
            _decksNavKey.currentState!.pop();
          }
        },
        child: child!,
      ),
      child: Scaffold(
        body: FadeIndexedStack(index: _index, children: _pages),
        bottomNavigationBar: TgBottomNav(
          currentIndex: _index,
          onTap: (i) {
            if (i == 0 && _index == 0) {
              _decksNavKey.currentState?.popUntil((r) => r.isFirst);
            }
            if (i == 1) svc.clearGroupsUnread();
            if (i == 2) svc.clearPartnersUnread();
            setState(() => _index = i);
          },
          items: [
            TgNavItem(
              icon: Icons.style_outlined,
              activeIcon: Icons.style,
              label: 'Decks',
              badge: svc.unread,
            ),
            TgNavItem(
              icon: Icons.forum_outlined,
              activeIcon: Icons.forum,
              label: 'Groups',
              badge: svc.groupsUnread,
            ),
            TgNavItem(
              icon: Icons.people_alt_outlined,
              activeIcon: Icons.people_alt,
              label: 'Partners',
              badge: svc.partnersUnread,
            ),
            const TgNavItem(icon: Icons.dynamic_feed_outlined, activeIcon: Icons.dynamic_feed, label: 'Threads'),
            const TgNavItem(icon: Icons.auto_awesome_outlined, activeIcon: Icons.auto_awesome, label: 'AI Tutor'),
          ],
        ),
      ),
    );
  }
}

class _NestedCanPopObserver extends NavigatorObserver {
  final ValueNotifier<bool> canPop;
  _NestedCanPopObserver(this.canPop);

  void _sync() {
    final next = navigator?.canPop() ?? false;
    if (canPop.value != next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        canPop.value = navigator?.canPop() ?? false;
      });
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _sync();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _sync();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _sync();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _sync();
}
