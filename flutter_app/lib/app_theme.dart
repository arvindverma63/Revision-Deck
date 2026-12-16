import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Palette (modern, light-first) ───────────────────────────────────────────
const kPrimary       = Color(0xFF2563EB); // accent: buttons, links, FAB, badges
const kHeader        = Color(0xFF1E40AF); // brand hero blocks (profile covers, practice header)
const kHeaderDark    = Color(0xFF1E3A8A);
const kBg            = Color(0xFFF5F7FB); // page background (light)
const kSurface       = Color(0xFFFFFFFF);
const kText          = Color(0xFF0F172A);
const kSub           = Color(0xFF64748B);
const kHint          = Color(0xFF94A3B8);
const kDivider       = Color(0xFFE6EAF0);
const kSuccess       = Color(0xFF16A34A);
const kWarning       = Color(0xFFF59E0B);
const kDanger        = Color(0xFFDC2626);
const kBubbleOut     = Color(0xFFDCE8FF);
const kBubbleOutMeta = Color(0xFF3B6FD8);
const kChatBgTop     = Color(0xFFF3F6FB);
const kChatBgBottom  = Color(0xFFE9EFF8);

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
    surface: Color(0xFF111827),
    bg: Color(0xFF0B1120),
    text: Color(0xFFF1F5F9),
    sub: Color(0xFF94A3B8),
    hint: Color(0xFF64748B),
    divider: Color(0xFF1F2937),
    header: Color(0xFF1E3A8A),
    headerDark: Color(0xFF172554),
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

  // ─── Layout density (Settings → Appearance → Layout) ───
  static const _densityKey = 'ui_density';
  static const defaultDensity = UiDensity.compact;
  static final ValueNotifier<UiDensity> density = ValueNotifier<UiDensity>(defaultDensity);

  static UiDensity parseDensity(String? raw) => switch (raw) {
        'comfortable' => UiDensity.comfortable,
        'extra_compact' => UiDensity.extraCompact,
        _ => defaultDensity,
      };

  static String serializeDensity(UiDensity d) => switch (d) {
        UiDensity.comfortable => 'comfortable',
        UiDensity.compact => 'compact',
        UiDensity.extraCompact => 'extra_compact',
      };

  static String densityLabel(UiDensity d) => switch (d) {
        UiDensity.comfortable => 'Comfortable',
        UiDensity.compact => 'Compact',
        UiDensity.extraCompact => 'Extra compact',
      };

  static Future<void> loadDensity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      density.value = parseDensity(prefs.getString(_densityKey));
    } catch (_) {}
  }

  static Future<void> setDensity(UiDensity next) async {
    density.value = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_densityKey, serializeDensity(next));
    } catch (_) {}
  }
}

/// How tightly the UI is packed. Compact is the default; Comfortable is the original roomier layout.
enum UiDensity { comfortable, compact, extraCompact }

/// Density values attached to ThemeData, so widgets rebuild when the user changes it.
class TgDensity extends ThemeExtension<TgDensity> {
  final UiDensity level;
  const TgDensity(this.level);

  static const fallback = TgDensity(ThemeController.defaultDensity);

  /// Multiplier for paddings and fixed heights (rows, bars, buttons).
  double get space => switch (level) {
        UiDensity.comfortable => 1.0,
        UiDensity.compact => 0.88,
        UiDensity.extraCompact => 0.78,
      };

  /// Multiplier applied on top of the phone's text size (see main.dart).
  double get text => switch (level) {
        UiDensity.comfortable => 1.0,
        UiDensity.compact => 0.94,
        UiDensity.extraCompact => 0.89,
      };

  VisualDensity get visual => switch (level) {
        UiDensity.comfortable => VisualDensity.standard,
        UiDensity.compact => VisualDensity.compact,
        UiDensity.extraCompact => const VisualDensity(horizontal: -3, vertical: -3),
      };

  bool get isCompact => level != UiDensity.comfortable;

  /// Scales a padding or fixed size by [space].
  double s(double v) => (v * space).roundToDouble();

  double get toolbarHeight => s(60);

  @override
  TgDensity copyWith({UiDensity? level}) => TgDensity(level ?? this.level);

  @override
  TgDensity lerp(ThemeExtension<TgDensity>? other, double t) =>
      other is TgDensity && t >= 0.5 ? other : this;
}

extension TgDensityContext on BuildContext {
  TgDensity get density => Theme.of(this).extension<TgDensity>() ?? TgDensity.fallback;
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
    GoogleFonts.inter(
      fontSize: size,
      fontWeight: w,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

// ─── Theme ───────────────────────────────────────────────────────────────────
ThemeData buildAppTheme([UiDensity density = ThemeController.defaultDensity]) =>
    _buildTheme(TgColors.light, TgDensity(density));
ThemeData buildDarkTheme([UiDensity density = ThemeController.defaultDensity]) =>
    _buildTheme(TgColors.dark, TgDensity(density));

ThemeData _buildTheme(TgColors c, TgDensity d) {
  final brightness = c.isDark ? Brightness.dark : Brightness.light;
  final buttonHeight = d.s(50);
  final baseText = c.isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;
  final text = GoogleFonts.interTextTheme(baseText).apply(bodyColor: c.text, displayColor: c.text);
  const white = Colors.white;
  OutlineInputBorder field(Color color, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: color, width: w));

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    extensions: [c, d],
    visualDensity: d.visual,
    materialTapTargetSize: d.isCompact ? MaterialTapTargetSize.shrinkWrap : null,
    colorScheme: ColorScheme.fromSeed(seedColor: kPrimary, brightness: brightness).copyWith(
      primary: kPrimary,
      surface: c.surface,
      onSurface: c.text,
      error: kDanger,
    ),
    textTheme: text,
    scaffoldBackgroundColor: c.bg,
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    // Clean light top bar: surface colour, bold dark title, hairline divider.
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: d.toolbarHeight,
      shape: Border(bottom: BorderSide(color: c.divider, width: 0.8)),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: c.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: c.isDark ? Brightness.dark : Brightness.light,
      ),
      titleTextStyle: tgStyle(22, w: FontWeight.w700, color: c.text, letterSpacing: -0.4),
      iconTheme: IconThemeData(color: c.text, size: 24),
      actionsIconTheme: IconThemeData(color: c.text, size: 24),
    ),
    // Tabs: dark selected label with a short rounded accent bar.
    tabBarTheme: TabBarThemeData(
      labelColor: c.text,
      unselectedLabelColor: c.sub,
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: kPrimary, width: 3),
        borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
      ),
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      labelStyle: tgStyle(15, w: FontWeight.w700),
      unselectedLabelStyle: tgStyle(15, w: FontWeight.w500),
      labelPadding: const EdgeInsets.symmetric(horizontal: 14),
      overlayColor: WidgetStatePropertyAll(kPrimary.withValues(alpha: 0.06)),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.divider),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      side: BorderSide(color: c.divider),
      backgroundColor: c.surface,
      labelStyle: tgStyle(13.5, w: FontWeight.w500, color: c.text),
    ),
    badgeTheme: const BadgeThemeData(backgroundColor: kDanger, textColor: white),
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
    // Rounded outlined fields (screens that need a bare field set border: InputBorder.none).
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: d.s(14), vertical: d.s(14)),
      hintStyle: tgStyle(15, color: c.hint),
      labelStyle: tgStyle(15, color: c.sub),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((s) => tgStyle(
            14,
            w: FontWeight.w500,
            color: s.contains(WidgetState.error)
                ? kDanger
                : (s.contains(WidgetState.focused) ? kPrimary : c.sub),
          )),
      border: field(c.divider),
      enabledBorder: field(c.divider),
      focusedBorder: field(kPrimary, 1.6),
      errorBorder: field(kDanger),
      focusedErrorBorder: field(kDanger, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kPrimary,
        foregroundColor: white,
        disabledBackgroundColor: kPrimary.withValues(alpha: 0.45),
        disabledForegroundColor: white,
        minimumSize: Size(64, buttonHeight),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: tgStyle(15, w: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: Size(64, buttonHeight),
        side: BorderSide(color: c.divider),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: tgStyle(15, w: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: tgStyle(15, w: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: kPrimary,
      foregroundColor: white,
      elevation: 2,
      highlightElevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: tgStyle(19, w: FontWeight.w700, color: c.text),
      contentTextStyle: tgStyle(15.5, color: c.sub, height: 1.4),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: c.divider,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.isDark ? const Color(0xFF1F2937) : const Color(0xFF0F172A),
      contentTextStyle: tgStyle(14, w: FontWeight.w500, color: white),
      actionTextColor: const Color(0xFF93C5FD),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
