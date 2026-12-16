import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_theme.dart';
import '../services/api_cache.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import 'onboarding/onboarding_screen.dart';

/// Shown over the whole app when an admin has blocked this account.
class BlockedScreen extends StatelessWidget {
  final String message;
  final GlobalKey<NavigatorState> navigatorKey;
  const BlockedScreen({super.key, required this.message, required this.navigatorKey});

  Future<void> _signOut() async {
    await ApiService.setDemoSession(null);
    await ApiService.setTestMode(false);
    ApiService.clearSession();
    await ApiCache.clear(); // saved data belongs to this account
    try {
      await AuthService().signOut();
    } catch (_) {}
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OnboardingScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Material(
      color: c.bg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(color: const Color(0xFFE5484D).withValues(alpha: 0.12), shape: BoxShape.circle),
                child: const Icon(Icons.block_rounded, size: 40, color: Color(0xFFE5484D)),
              ),
              const SizedBox(height: 20),
              Text('Account blocked', textAlign: TextAlign.center, style: tgStyle(22, w: FontWeight.w700)),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center, style: tgStyle(15, color: c.sub, height: 1.4)),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => launchUrl(Uri.parse('https://revisiondeck.in/contact'),
                      mode: LaunchMode.externalApplication),
                  child: const Text('Contact us'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(onPressed: _signOut, child: const Text('Sign out')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
