import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_theme.dart';
import '../services/api_service.dart';
import '../screens/settings/settings_screen.dart';
import 'tg_widgets.dart';

/// Your profile photo at the start of each main tab's app bar. Tapping it opens Settings
/// (profile, preferences, plan, help), the way Instagram and X do it.
///
/// Users said they couldn't find Settings, so the photo carries a small gear badge, and the
/// first time the app opens after this change a hint bubble points at it once.
class TgProfileButton extends StatefulWidget {
  const TgProfileButton({super.key});

  @override
  State<TgProfileButton> createState() => _TgProfileButtonState();
}

class _TgProfileButtonState extends State<TgProfileButton> {
  static const _hintKey = 'settings_hint_shown_v1';

  /// Every main tab has its own button; only one of them may show the hint.
  static bool _hintClaimed = false;

  final _tooltipKey = GlobalKey<TooltipState>();
  Timer? _hintTimer;
  String _name = '';
  String? _avatar;

  @override
  void initState() {
    super.initState();
    _load();
    _maybeShowHint();
  }

  Future<void> _load() async {
    try {
      final me = await context.read<ApiService>().me();
      if (!mounted) return;
      final av = (me['avatar_url'] ?? '').toString().trim();
      setState(() {
        _name = (me['name'] ?? '').toString();
        _avatar = av.isEmpty ? null : av;
      });
    } catch (_) {}
  }

  Future<void> _maybeShowHint() async {
    if (_hintClaimed) return;
    _hintClaimed = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_hintKey) == true) return;
      // Let the home screen settle (splash fade, first data) before pointing at the button.
      _hintTimer = Timer(const Duration(milliseconds: 1200), () {
        if (!mounted) return;
        _tooltipKey.currentState?.ensureTooltipVisible();
        prefs.setBool(_hintKey, true);
      });
    } catch (_) {
      // No storage (tests, rare plugin failure): skip the hint, the gear badge is still there.
    }
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    if (mounted) _load(); // name or photo may have changed
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Semantics(
          button: true,
          label: 'Settings and profile',
          child: Tooltip(
            key: _tooltipKey,
            message: 'Settings & profile are here',
            showDuration: const Duration(seconds: 5),
            preferBelow: true,
            verticalOffset: 26,
            child: GestureDetector(
              onTap: _open,
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 1.6),
                      ),
                      child: TgAvatar(
                        name: _name.isEmpty ? 'Me' : _name,
                        imageUrl: _avatar,
                        size: 32,
                        onTap: _open,
                      ),
                    ),
                    // Gear badge: says "settings" at a glance.
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: IgnorePointer(
                        child: Container(
                          width: 17,
                          height: 17,
                          decoration: BoxDecoration(
                            color: kPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.surface, width: 1.6),
                          ),
                          child: const Icon(Icons.settings_rounded, size: 11, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
