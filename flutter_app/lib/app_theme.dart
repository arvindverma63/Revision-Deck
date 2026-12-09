import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Palette (Telegram-inspired) ─────────────────────────────────────────────
const kPrimary       = Color(0xFF3390EC); // accent: buttons, links, FAB, badges
const kHeader        = Color(0xFF517DA2); // app bar (light)
const kHeaderDark    = Color(0xFF426A8C);
const kBg            = Color(0xFFF0F0F0); // grouped background (light)
const kSurface       = Color(0xFFFFFFFF);
const kText          = Color(0xFF222222);
const kSub           = Color(0xFF8A8A8E);
const kHint          = Color(0xFFA8A8AD);
const kDivider       = Color(0xFFE7E7E7);
const kSuccess       = Color(0xFF4FAE4E);
const kWarning       = Color(0xFFF2A43A);
const kDanger        = Color(0xFFE53935);
const kBubbleOut     = Color(0xFFEFFDDE);
const kBubbleOutMeta = Color(0xFF5DAE5A);
const kChatBgTop     = Color(0xFFD6E4C4);
const kChatBgBottom  = Color(0xFFB4D2D6);

const kExams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

/// Theme-adaptive Telegram surface/text/chat colors attached to ThemeData.
class TgColors extends ThemeExtension<TgColors> {
  final Color surface;
  final Color bg;
  final Color text;
  final Color sub;
  final Color hint;
  final Color divider;
  final Color header;
  final Color headerDark;
  final Color bubbleOut;
  final Color bubbleOutMeta;
  final Color chatBgTop;
  final Color chatBgBottom;
  final bool isDark;

  const TgColors({
    required this.surface,
    required this.bg,
    required this.text,
    required this.sub,
    required this.hint,
    required this.divider,
    required this.header,
    required this.headerDark,
    required this.bubbleOut,
    required this.bubbleOutMeta,
    required this.chatBgTop,
    required this.chatBgBottom,
    required this.isDark,
  });

  static const light = TgColors(
    surface: kSurface,
    bg: kBg,
    text: kText,
    sub: kSub,
    hint: kHint,
    divider: kDivider,
    header: kHeader,
    headerDark: kHeaderDark,
    bubbleOut: kBubbleOut,
    bubbleOutMeta: kBubbleOutMeta,
    chatBgTop: kChatBgTop,
    chatBgBottom: kChatBgBottom,
    isDark: false,
  );

  static const dark = TgColors(
    surface: Color(0xFF1E2732),
    bg: Color(0xFF151D26),
    text: Color(0xFFEFF2F5),
    sub: Color(0xFF8B9AA9),
    hint: Color(0xFF687786),
    divider: Color(0xFF2B3846),
    header: Color(0xFF1F2B38),
    headerDark: Color(0xFF17212B),
    bubbleOut: Color(0xFF2B5278),
    bubbleOutMeta: Color(0xFF8DB9E2),
    chatBgTop: Color(0xFF111B24),
    chatBgBottom: Color(0xFF182430),
    isDark: true,
  );

  @override
  TgColors copyWith({
    Color? surface,
    Color? bg,
    Color? text,
    Color? sub,
    Color? hint,
    Color? divider,
    Color? header,
    Color? headerDark,
    Color? bubbleOut,
    Color? bubbleOutMeta,
    Color? chatBgTop,
    Color? chatBgBottom,
    bool? isDark,
  }) =>
      TgColors(
        surface: surface ?? this.surface,
        bg: bg ?? this.bg,
        text: text ?? this.text,
        sub: sub ?? this.sub,
        hint: hint ?? this.hint,
        divider: divider ?? this.divider,
        header: header ?? this.header,
        headerDark: headerDark ?? this.headerDark,
        bubbleOut: bubbleOut ?? this.bubbleOut,
        bubbleOutMeta: bubbleOutMeta ?? this.bubbleOutMeta,
        chatBgTop: chatBgTop ?? this.chatBgTop,
        chatBgBottom: chatBgBottom ?? this.chatBgBottom,
        isDark: isDark ?? this.isDark,
      );

  @override
  TgColors lerp(ThemeExtension<TgColors>? other, double t) {
    if (other is! TgColors) return this;
    return TgColors(
      surface: Color.lerp(surface, other.surface, t)!,
      bg: Color.lerp(bg, other.bg, t)!,
      text: Color.lerp(text, other.text, t)!,
      sub: Color.lerp(sub, other.sub, t)!,
      hint: Color.lerp(hint, other.hint, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      header: Color.lerp(header, other.header, t)!,
      headerDark: Color.lerp(headerDark, other.headerDark, t)!,
      bubbleOut: Color.lerp(bubbleOut, other.bubbleOut, t)!,
      bubbleOutMeta: Color.lerp(bubbleOutMeta, other.bubbleOutMeta, t)!,
      chatBgTop: Color.lerp(chatBgTop, other.chatBgTop, t)!,
      chatBgBottom: Color.lerp(chatBgBottom, other.chatBgBottom, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension TgThemeContext on BuildContext {
  TgColors get tg => Theme.of(this).extension<TgColors>() ?? TgColors.light;
}

/// Persists the user's light / dark / system theme preference.
class ThemeController {
  static const _prefKey = 'theme_mode';
  static final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(ThemeMode.light);

  static ThemeMode parse(String? raw) => switch (raw) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };

  static String serialize(ThemeMode m) => switch (m) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  static String labelFor(ThemeMode m) => switch (m) {
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
        ThemeMode.system => 'System default',
      };

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = parse(prefs.getString(_prefKey));
    } catch (_) {}
  }

  static Future<void> setMode(ThemeMode next) async {
    mode.value = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, serialize(next));
    } catch (_) {}
  }
}

const _kAvatarPalette = [
  [Color(0xFFFF885E), Color(0xFFFF516A)], // red
  [Color(0xFFFFCD6A), Color(0xFFFFA85C)], // orange
  [Color(0xFF82B1FF), Color(0xFF665FFF)], // violet
  [Color(0xFFA0DE7E), Color(0xFF54CB68)], // green
  [Color(0xFF53EDD6), Color(0xFF28C9B7)], // cyan
  [Color(0xFF72D5FD), Color(0xFF2A9EF1)], // blue
  [Color(0xFFE0A2F3), Color(0xFFD669ED)], // pink
];

const _kExamPalette = {'UPSC': 0, 'SSC': 1, 'CA': 2, 'GATE': 3, 'JEE': 5, 'NEET': 6};

List<Color> avatarColors(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _kAvatarPalette[h % _kAvatarPalette.length];
}

List<Color> examColors(String exam) => _kAvatarPalette[_kExamPalette[exam] ?? 4];

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return (parts[0].characters.first + parts[1].characters.first).toUpperCase();
}

TextStyle tgStyle(
  double size, {
  FontWeight w = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
}) =>
    GoogleFonts.roboto(
      fontSize: size,
      fontWeight: w,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

// ─── Theme ───────────────────────────────────────────────────────────────────
ThemeData buildAppTheme() => _buildTheme(TgColors.light);
ThemeData buildDarkTheme() => _buildTheme(TgColors.dark);

ThemeData _buildTheme(TgColors c) {
  final brightness = c.isDark ? Brightness.dark : Brightness.light;
  final baseText = c.isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;
  final text = GoogleFonts.robotoTextTheme(baseText).apply(bodyColor: c.text, displayColor: c.text);
  const white = Colors.white;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    extensions: [c],
    colorScheme: ColorScheme.fromSeed(seedColor: kPrimary, brightness: brightness).copyWith(
      primary: kPrimary,
      surface: c.surface,
      onSurface: c.text,
      error: kDanger,
    ),
    textTheme: text,
    scaffoldBackgroundColor: c.surface,
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: c.header,
      foregroundColor: white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 56,
      systemOverlayStyle: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      titleTextStyle: tgStyle(20, w: FontWeight.w500, color: white),
      iconTheme: const IconThemeData(color: white, size: 24),
      actionsIconTheme: const IconThemeData(color: white, size: 24),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: white,
      unselectedLabelColor: white.withValues(alpha: 0.65),
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: white, width: 3),
        borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
      ),
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      labelStyle: tgStyle(15, w: FontWeight.w500),
      unselectedLabelStyle: tgStyle(15, w: FontWeight.w500),
      overlayColor: WidgetStatePropertyAll(white.withValues(alpha: 0.1)),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: c.surface,
      elevation: 0,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: kPrimary,
      unselectedItemColor: c.sub,
      selectedLabelStyle: tgStyle(11, w: FontWeight.w500),
      unselectedLabelStyle: tgStyle(11),
      selectedIconTheme: const IconThemeData(size: 25),
      unselectedIconTheme: const IconThemeData(size: 25),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 10),
      hintStyle: tgStyle(16, color: c.hint),
      labelStyle: tgStyle(16, color: c.sub),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((s) => tgStyle(
            15,
            color: s.contains(WidgetState.error)
                ? kDanger
                : (s.contains(WidgetState.focused) ? kPrimary : c.sub),
          )),
      border: UnderlineInputBorder(borderSide: BorderSide(color: c.divider)),
      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.divider)),
      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: kPrimary, width: 2)),
      errorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: kDanger)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kPrimary,
        foregroundColor: white,
        disabledBackgroundColor: kPrimary.withValues(alpha: 0.5),
        disabledForegroundColor: white,
        minimumSize: const Size(64, 48),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: tgStyle(15, w: FontWeight.w500),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kPrimary,
        minimumSize: const Size(64, 48),
        side: BorderSide(color: c.divider),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: tgStyle(15, w: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: tgStyle(15, w: FontWeight.w500),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kPrimary,
      foregroundColor: white,
      elevation: 3,
      highlightElevation: 5,
      shape: CircleBorder(),
    ),
    dividerTheme: DividerThemeData(color: c.divider, thickness: 0.7, space: 0.7),
    listTileTheme: ListTileThemeData(
      iconColor: c.sub,
      titleTextStyle: tgStyle(16, color: c.text),
      subtitleTextStyle: tgStyle(14, color: c.sub),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? kPrimary : (c.isDark ? const Color(0xFF3B4A5B) : const Color(0xFFD5D5D8)),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titleTextStyle: tgStyle(19, w: FontWeight.w500, color: c.text),
      contentTextStyle: tgStyle(16, color: c.text),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.isDark ? const Color(0xFF2B3846) : const Color(0xFF2E2E2E),
      contentTextStyle: tgStyle(14, color: white),
      actionTextColor: const Color(0xFF7CC2FF),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: kPrimary,
      linearTrackColor: c.divider,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: kPrimary,
      selectionHandleColor: kPrimary,
      selectionColor: kPrimary.withValues(alpha: 0.25),
    ),
  );
}
