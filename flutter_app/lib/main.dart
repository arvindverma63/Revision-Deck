import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'services/auth_service.dart';
import 'services/api_service.dart';
import 'services/notification_service.dart';
import 'screens/splash_screen.dart';
import 'screens/blocked_screen.dart';
import 'widgets/offline_banner.dart';
import 'widgets/chat_wallpaper.dart';
import 'app_theme.dart';
import 'widgets/celebrations.dart' show appNavigatorKey;

@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}


void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (!kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
  }
  await ApiService.loadTestMode();
  await ThemeController.load();
  await ThemeController.loadDensity();
  await ChatWallpaperController.load();
  try {
    await NotificationService.instance.init();
  } catch (_) {
    // Reminders are optional; the app works without them.
  }
  runApp(const RevisionDeckApp());
}

class RevisionDeckApp extends StatelessWidget {
  const RevisionDeckApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<ApiService>(create: (_) => ApiService()),
      ],
      child: ListenableBuilder(
        listenable: Listenable.merge([ThemeController.mode, ThemeController.density]),
        builder: (_, __) {
          final density = ThemeController.density.value;
          final textFactor = TgDensity(density).text;
          return MaterialApp(
            navigatorKey: appNavigatorKey,
            title: 'RevisionDeck',
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(density),
            darkTheme: buildDarkTheme(density),
            themeMode: ThemeController.mode.value,
            // Respect the phone's font size, but cap it so very large settings can't break layouts.
            // Compact layouts shrink text a little on top of that.
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              final clamped = mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.3);
              final scaler = textFactor == 1.0
                  ? clamped
                  : TextScaler.linear((clamped.scale(14) / 14 * textFactor).clamp(0.8, 1.3));
              return MediaQuery(
                data: mq.copyWith(textScaler: scaler),
                // An admin-blocked account sees only the blocked screen.
                // Drawn over the app (the navigator stays mounted so Sign out can reset it).
                child: ValueListenableBuilder<String?>(
                  valueListenable: ApiService.blocked,
                  builder: (_, blocked, __) => Stack(
                    children: [
                      OfflineBanner(child: child!),
                      if (blocked != null)
                        Positioned.fill(child: BlockedScreen(message: blocked, navigatorKey: appNavigatorKey)),
                    ],
                  ),
                ),
              );
            },
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
