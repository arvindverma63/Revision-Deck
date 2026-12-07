import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../widgets/tg_bottom_nav.dart';
import '../../services/api_service.dart';
import '../../services/notification_service.dart';
import '../decks/decks_screen.dart';
import '../matching/match_screen.dart';
import '../groups/groups_screen.dart';
import '../ai/ai_generator_screen.dart';
import '../settings/settings_screen.dart';
import '../notifications/notifications_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  StreamSubscription<String?>? _tapSub;
  late final AppLifecycleListener _lifecycle;

  static const _pages = [
    DecksScreen(),
    GroupsScreen(),
    MatchScreen(),
    AiGeneratorScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    final svc = NotificationService.instance;
    _tapSub = svc.taps.listen((_) => _openNotifications());
    _lifecycle = AppLifecycleListener(onResume: _catchUp);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (svc.launchPayload != null) {
        svc.launchPayload = null;
        _openNotifications();
      }
      _catchUp();
    });
  }

  /// Generates any due scheduled decks and refreshes the bell badge.
  Future<void> _catchUp() async {
    final generated = await NotificationService.instance.runDueAndRefresh(context.read<ApiService>());
    if (!mounted || generated == 0) return;
    ApiService.decksChanged.value++;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(generated == 1 ? 'Your scheduled deck is ready' : '$generated scheduled decks are ready'),
      action: SnackBarAction(label: 'View', onPressed: _openNotifications),
    ));
  }

  void _openNotifications() {
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  @override
  void dispose() {
    _tapSub?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: FadeIndexedStack(index: _index, children: _pages),
      bottomNavigationBar: TgBottomNav(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: [
          TgNavItem(
            icon: Icons.style_outlined,
            activeIcon: Icons.style,
            label: 'Decks',
            badge: NotificationService.instance.unread,
          ),
          const TgNavItem(icon: Icons.forum_outlined, activeIcon: Icons.forum, label: 'Groups'),
          const TgNavItem(icon: Icons.people_alt_outlined, activeIcon: Icons.people_alt, label: 'Partners'),
          const TgNavItem(icon: Icons.auto_awesome_outlined, activeIcon: Icons.auto_awesome, label: 'AI Tutor'),
          const TgNavItem(icon: Icons.settings_outlined, activeIcon: Icons.settings, label: 'Settings'),
        ],
      ),
    );
  }
}
