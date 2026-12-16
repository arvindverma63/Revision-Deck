import 'package:flutter/material.dart';

import '../services/api_service.dart';

/// A slim bar above the app while the server can't be reached; the app below keeps working on
/// saved data. It slides away when the connection is back.
class OfflineBanner extends StatelessWidget {
  final Widget child;
  const OfflineBanner({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ApiService.offline,
      builder: (context, offline, _) {
        final mq = MediaQuery.of(context);
        final dark = Theme.of(context).brightness == Brightness.dark;
        return Column(
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              child: offline
                  ? Material(
                      color: dark ? const Color(0xFF3A3A3C) : const Color(0xFF1C1C1E),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(16, mq.padding.top + 4, 16, 6),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.cloud_off_rounded, size: 15, color: Colors.white70),
                            SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                "You're offline · showing saved data",
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            Expanded(
              // The bar already covers the status bar, so the app below doesn't pad for it again.
              child: MediaQuery(
                data: offline ? mq.removePadding(removeTop: true).removeViewPadding(removeTop: true) : mq,
                child: child,
              ),
            ),
          ],
        );
      },
    );
  }
}
