import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';
import '../screens/settings/settings_screen.dart';
import 'tg_widgets.dart';

/// Your profile photo at the start of each main tab's app bar. Tapping it opens Settings
/// (profile, preferences, plan, help), the way Instagram and X do it.
class TgProfileButton extends StatefulWidget {
  const TgProfileButton({super.key});

  @override
  State<TgProfileButton> createState() => _TgProfileButtonState();
}

class _TgProfileButtonState extends State<TgProfileButton> {
  String _name = '';
  String? _avatar;

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _open() async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    if (mounted) _load(); // name or photo may have changed
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Semantics(
          button: true,
          label: 'Profile and settings',
          child: Tooltip(
            message: 'Profile and settings',
            child: Container(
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
          ),
        ),
      ),
    );
  }
}
