import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_theme.dart';

/// A chat wallpaper: a colour wash (separate light and dark versions), optionally with the
/// study doodle pattern on top, like WhatsApp's and Telegram's chat backgrounds.
class ChatWallpaper {
  final String id;
  final String label;
  final List<Color> light;
  final List<Color> dark;
  final bool pattern;
  const ChatWallpaper(this.id, this.label, {required this.light, required this.dark, this.pattern = true});

  /// The photo the student picked (see [ChatWallpaperController.photoPath]).
  static const photoId = 'photo';

  static const presets = <ChatWallpaper>[
    ChatWallpaper('doodle', 'Classic',
        light: [Color(0xFFEFE7DD), Color(0xFFE6DCCF)], dark: [Color(0xFF0B141A), Color(0xFF101D25)]),
    ChatWallpaper('sky', 'Sky',
        light: [Color(0xFFCFE3F7), Color(0xFFE3D7F4)], dark: [Color(0xFF111B24), Color(0xFF1B1D30)]),
    ChatWallpaper('meadow', 'Meadow',
        light: [Color(0xFFC9E4C0), Color(0xFFE6E8B9)], dark: [Color(0xFF0F1D16), Color(0xFF1A2118)]),
    ChatWallpaper('peach', 'Peach',
        light: [Color(0xFFF8DCCB), Color(0xFFF4C6D2)], dark: [Color(0xFF231A1C), Color(0xFF2A1B24)]),
    ChatWallpaper('lavender', 'Lavender',
        light: [Color(0xFFDDD6F3), Color(0xFFCDE3F4)], dark: [Color(0xFF19172A), Color(0xFF14202C)]),
    ChatWallpaper('mint', 'Mint',
        light: [Color(0xFFCDEEE6), Color(0xFFD8EAF6)], dark: [Color(0xFF0E1E1D), Color(0xFF122029)]),
    ChatWallpaper('night', 'Night',
        light: [Color(0xFF2B3A55), Color(0xFF3E2F5B)], dark: [Color(0xFF0A0F1A), Color(0xFF150F22)]),
    ChatWallpaper('plain', 'Plain', light: [kChatBgTop, kChatBgBottom], dark: [Color(0xFF111B24), Color(0xFF182430)], pattern: false),
  ];

  static ChatWallpaper byId(String id) => presets.firstWhere((w) => w.id == id, orElse: () => presets.first);
}

/// The chosen wallpaper, kept in preferences (Settings → Chat wallpaper).
class ChatWallpaperController {
  ChatWallpaperController._();

  static const _key = 'chat_wallpaper';
  static const _photoKey = 'chat_wallpaper_photo';
  static const _patternKey = 'chat_wallpaper_pattern';

  /// A preset id, or [ChatWallpaper.photoId].
  static final ValueNotifier<String> selected = ValueNotifier<String>(ChatWallpaper.presets.first.id);
  static final ValueNotifier<String?> photoPath = ValueNotifier<String?>(null);

  /// Doodles on or off for the colour wallpapers.
  static final ValueNotifier<bool> showPattern = ValueNotifier<bool>(true);

  static Listenable get all => Listenable.merge([selected, photoPath, showPattern]);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final photo = prefs.getString(_photoKey);
      photoPath.value = (photo != null && File(photo).existsSync()) ? photo : null;
      final id = prefs.getString(_key) ?? ChatWallpaper.presets.first.id;
      selected.value = (id == ChatWallpaper.photoId && photoPath.value == null) ? ChatWallpaper.presets.first.id : id;
      showPattern.value = prefs.getBool(_patternKey) ?? true;
    } catch (_) {}
  }

  static Future<void> select(String id) async {
    selected.value = id;
    try {
      (await SharedPreferences.getInstance()).setString(_key, id);
    } catch (_) {}
  }

  static Future<void> setPattern(bool on) async {
    showPattern.value = on;
    try {
      (await SharedPreferences.getInstance()).setBool(_patternKey, on);
    } catch (_) {}
  }

  /// Copies a picked photo into the app's own folder (the original may be deleted) and selects it.
  static Future<void> usePhoto(String pickedPath) async {
    final dir = await getApplicationDocumentsDirectory();
    final dest = '${dir.path}${Platform.pathSeparator}chat_wallpaper_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(pickedPath).copy(dest);
    final old = photoPath.value;
    photoPath.value = dest;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_photoKey, dest);
    } catch (_) {}
    await select(ChatWallpaper.photoId);
    if (old != null && old != dest) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }
}

/// Paints the chosen wallpaper behind [child]. [override] previews a choice without saving it.
class ChatWallpaperView extends StatelessWidget {
  final Widget child;
  final String? overrideId;
  final bool? overridePattern;
  const ChatWallpaperView({super.key, required this.child, this.overrideId, this.overridePattern});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ChatWallpaperController.all,
      builder: (context, _) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final id = overrideId ?? ChatWallpaperController.selected.value;
        final photo = ChatWallpaperController.photoPath.value;
        final Widget bg;
        if (id == ChatWallpaper.photoId && photo != null) {
          bg = Stack(
            fit: StackFit.expand,
            children: [
              Image.file(File(photo), fit: BoxFit.cover, gaplessPlayback: true),
              // Dim the photo a little so bubbles and date pills stay readable (more in dark mode).
              ColoredBox(color: Colors.black.withValues(alpha: dark ? 0.38 : 0.08)),
            ],
          );
        } else {
          final w = ChatWallpaper.byId(id);
          final pattern = w.pattern && (overridePattern ?? ChatWallpaperController.showPattern.value);
          final colors = dark ? w.dark : w.light;
          final darkWash = dark || w.id == 'night';
          bg = DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
            ),
            child: pattern
                ? RepaintBoundary(
                    child: CustomPaint(
                      isComplex: true,
                      willChange: false,
                      painter: StudyDoodlePainter(
                        color: darkWash ? Colors.white.withValues(alpha: 0.055) : Colors.black.withValues(alpha: 0.07),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  )
                : const SizedBox.expand(),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(child: bg),
            child,
          ],
        );
      },
    );
  }
}

/// Repeating tile of small study doodles (books, pencils, bulbs, formulas…), drawn once and cached.
class StudyDoodlePainter extends CustomPainter {
  final Color color;
  StudyDoodlePainter({required this.color});

  static const _tile = 168.0;

  // (icon, x, y, size, rotation in degrees) inside one tile; offsets avoid a visible grid.
  static const _items = <(IconData, double, double, double, double)>[
    (Icons.menu_book_rounded, 14, 12, 26, -12),
    (Icons.edit_outlined, 70, 6, 20, 24),
    (Icons.lightbulb_outline_rounded, 120, 18, 24, -8),
    (Icons.functions_rounded, 34, 58, 22, 10),
    (Icons.school_outlined, 96, 62, 26, -18),
    (Icons.science_outlined, 146, 74, 20, 14),
    (Icons.calculate_outlined, 8, 104, 22, 8),
    (Icons.star_border_rounded, 58, 100, 18, -20),
    (Icons.psychology_outlined, 104, 116, 24, 12),
    (Icons.chat_bubble_outline_rounded, 150, 130, 18, -6),
    (Icons.timer_outlined, 34, 140, 20, -14),
    (Icons.emoji_events_outlined, 76, 146, 20, 18),
  ];

  static final Map<int, List<TextPainter>> _glyphs = {};

  List<TextPainter> _painters() => _glyphs.putIfAbsent(color.toARGB32(), () {
        return [
          for (final (icon, _, _, size, _) in _items)
            TextPainter(
              textDirection: TextDirection.ltr,
              text: TextSpan(
                text: String.fromCharCode(icon.codePoint),
                style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: size, color: color),
              ),
            )..layout(),
        ];
      });

  @override
  void paint(Canvas canvas, Size size) {
    final glyphs = _painters();
    canvas.clipRect(Offset.zero & size);
    for (var ty = 0.0; ty < size.height; ty += _tile) {
      // Every other row shifts half a tile, so the repeat is less obvious.
      final shift = ((ty / _tile).round().isOdd) ? _tile / 2 : 0.0;
      for (var tx = -shift; tx < size.width; tx += _tile) {
        for (var i = 0; i < _items.length; i++) {
          final (_, x, y, _, deg) = _items[i];
          final g = glyphs[i];
          canvas.save();
          canvas.translate(tx + x + g.width / 2, ty + y + g.height / 2);
          canvas.rotate(deg * math.pi / 180);
          g.paint(canvas, Offset(-g.width / 2, -g.height / 2));
          canvas.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(StudyDoodlePainter old) => old.color != color;
}
