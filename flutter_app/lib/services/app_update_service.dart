import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Checks Google Play In-App Updates on Android and triggers native auto-update prompts.
class AppUpdateService {
  static const _channel = MethodChannel('com.revisiondeck.app/update');
  static bool _checkedThisSession = false;

  @visibleForTesting
  static void resetForTest() {
    _checkedThisSession = false;
  }

  /// Checks once per app session for a newer Play Store release.
  /// No-ops safely on web, non-Android platforms, or sideloaded APKs.
  static Future<String> checkForPlayUpdate({VoidCallback? onUpdateDownloaded}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return 'unsupported';
    }
    if (onUpdateDownloaded != null) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onUpdateDownloaded') {
          onUpdateDownloaded();
        }
      });
    }
    if (_checkedThisSession) return 'skipped';
    _checkedThisSession = true;
    try {
      final status = await _channel.invokeMethod<String>('checkAndStartUpdate');
      if (status == 'downloaded') {
        onUpdateDownloaded?.call();
      }
      return status ?? 'unavailable';
    } catch (_) {
      return 'unavailable';
    }
  }

  /// Convenience helper for screens: runs [checkForPlayUpdate] and shows a restart SnackBar when downloaded.
  static Future<String> checkAndPrompt(BuildContext context) {
    return checkForPlayUpdate(
      onUpdateDownloaded: () {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('An app update is ready to install'),
          duration: Duration(seconds: 8),
          action: SnackBarAction(
            label: 'Restart',
            onPressed: completeUpdate,
          ),
        ));
      },
    );
  }

  /// Installs a downloaded flexible update and restarts the app.
  static Future<bool> completeUpdate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      return (await _channel.invokeMethod<bool>('completeUpdate')) ?? false;
    } catch (_) {
      return false;
    }
  }
}
