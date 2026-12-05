import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ─── Palette (Telegram-inspired) ─────────────────────────────────────────────
const kPrimary       = Color(0xFF3390EC); // accent: buttons, links, FAB, badges
const kHeader        = Color(0xFF517DA2); // app bar
const kHeaderDark    = Color(0xFF426A8C);
const kBg            = Color(0xFFF0F0F0); // grouped background (settings, forms)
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
  Color color = kText,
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
ThemeData buildAppTheme() {
  final text = GoogleFonts.robotoTextTheme().apply(bodyColor: kText, displayColor: kText);
  const white = Colors.white;

  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: kPrimary).copyWith(
      primary: kPrimary,
      surface: kSurface,
      onSurface: kText,
      error: kDanger,
    ),
    textTheme: text,
    scaffoldBackgroundColor: kSurface,
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: kHeader,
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
      backgroundColor: kSurface,
      elevation: 0,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: kPrimary,
      unselectedItemColor: kSub,
      selectedLabelStyle: tgStyle(11, w: FontWeight.w500),
      unselectedLabelStyle: tgStyle(11),
      selectedIconTheme: const IconThemeData(size: 25),
      unselectedIconTheme: const IconThemeData(size: 25),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 10),
      hintStyle: tgStyle(16, color: kHint),
      labelStyle: tgStyle(16, color: kSub),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((s) => tgStyle(
            15,
            color: s.contains(WidgetState.error)
                ? kDanger
                : (s.contains(WidgetState.focused) ? kPrimary : kSub),
          )),
      border: const UnderlineInputBorder(borderSide: BorderSide(color: kDivider)),
      enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: kDivider)),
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
        side: const BorderSide(color: kDivider),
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
    dividerTheme: const DividerThemeData(color: kDivider, thickness: 0.7, space: 0.7),
    listTileTheme: ListTileThemeData(
      iconColor: kSub,
      titleTextStyle: tgStyle(16),
      subtitleTextStyle: tgStyle(14, color: kSub),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? kPrimary : const Color(0xFFD5D5D8),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: kSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titleTextStyle: tgStyle(19, w: FontWeight.w500),
      contentTextStyle: tgStyle(16),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF2E2E2E),
      contentTextStyle: tgStyle(14, color: white),
      actionTextColor: const Color(0xFF7CC2FF),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: kPrimary,
      linearTrackColor: kDivider,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: kPrimary,
      selectionHandleColor: kPrimary,
      selectionColor: kPrimary.withValues(alpha: 0.25),
    ),
  );
}
