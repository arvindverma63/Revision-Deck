import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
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
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: kDivider, width: 0.7)),
        ),
        child: BottomNavigationBar(
          currentIndex: _index,
          onTap: (i) => setState(() => _index = i),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.style_outlined),
              activeIcon: Icon(Icons.style),
              label: 'Decks',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.forum_outlined),
              activeIcon: Icon(Icons.forum),
              label: 'Groups',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.people_alt_outlined),
              activeIcon: Icon(Icons.people_alt),
              label: 'Partners',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.auto_awesome_outlined),
              activeIcon: Icon(Icons.auto_awesome),
              label: 'AI Tutor',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              activeIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
