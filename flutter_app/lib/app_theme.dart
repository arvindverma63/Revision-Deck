import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ─── Brand colours ───────────────────────────────────────────────────────────
const kPrimary   = Color(0xFF2F80ED);
const kPrimaryDk = Color(0xFF1A5FB4);
const kBg        = Color(0xFFF0F2F5);
const kSurface   = Color(0xFFFFFFFF);
const kText      = Color(0xFF101828);
const kSub       = Color(0xFF6B7280);
const kDivider   = Color(0xFFE5E7EB);
const kSuccess   = Color(0xFF10B981);
const kWarning   = Color(0xFFF59E0B);
const kDanger    = Color(0xFFEF4444);

// ─── Gradient avatar palette ─────────────────────────────────────────────────
const _kGradients = [
  [Color(0xFF667EEA), Color(0xFF764BA2)],
  [Color(0xFFF093FB), Color(0xFFF5576C)],
  [Color(0xFF4FACFE), Color(0xFF00F2FE)],
  [Color(0xFF43E97B), Color(0xFF38F9D7)],
  [Color(0xFFFA709A), Color(0xFFFEE140)],
  [Color(0xFF30CFD0), Color(0xFF330867)],
  [Color(0xFFA18CD1), Color(0xFFFBC2EB)],
  [Color(0xFFF6D365), Color(0xFFFDA085)],
  [Color(0xFF96FBC4), Color(0xFFF9F586)],
  [Color(0xFFE0C3FC), Color(0xFF8EC5FC)],
];

List<Color> avatarGradient(String name) {
  final idx = name.isNotEmpty ? name.codeUnitAt(0) % _kGradients.length : 0;
  return _kGradients[idx];
}

// ─── App Theme ───────────────────────────────────────────────────────────────
ThemeData buildAppTheme() {
  final base = GoogleFonts.interTextTheme();
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kPrimary,
      brightness: Brightness.light,
    ).copyWith(
      primary: kPrimary,
      surface: kSurface,
      onSurface: kText,
    ),
    textTheme: base,
    scaffoldBackgroundColor: kBg,
    appBarTheme: AppBarTheme(
      backgroundColor: kSurface,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: kDivider,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: kText,
      ),
      iconTheme: const IconThemeData(color: kText),
      actionsIconTheme: const IconThemeData(color: kPrimary),
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: kSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kDivider),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kDivider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kPrimary, width: 1.5),
      ),
      hintStyle: const TextStyle(color: kSub, fontSize: 14),
      labelStyle: const TextStyle(color: kSub),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kPrimary,
        minimumSize: const Size(double.infinity, 50),
        side: const BorderSide(color: kPrimary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    dividerTheme: const DividerThemeData(color: kDivider, space: 0, thickness: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kSurface,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      indicatorColor: kPrimary.withOpacity(0.12),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return GoogleFonts.inter(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: selected ? kPrimary : kSub,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? kPrimary : kSub, size: 22);
      }),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorColor: kPrimary,
      labelColor: kPrimary,
      unselectedLabelColor: kSub,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
      unselectedLabelStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w400),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kPrimary,
      foregroundColor: Colors.white,
      elevation: 4,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: kText,
      contentTextStyle: GoogleFonts.inter(color: Colors.white, fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      behavior: SnackBarBehavior.floating,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: kBg,
      selectedColor: kPrimary.withOpacity(0.12),
      side: const BorderSide(color: kDivider),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: GoogleFonts.inter(fontSize: 13),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    ),
  );
}

// ─── Shared widgets ──────────────────────────────────────────────────────────

class AvatarCircle extends StatelessWidget {
  final String name;
  final double radius;
  final double fontSize;

  const AvatarCircle({super.key, required this.name, this.radius = 22, this.fontSize = 16});

  @override
  Widget build(BuildContext context) {
    final colors = avatarGradient(name);
    final letter = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      alignment: Alignment.center,
      child: Text(letter,
          style: TextStyle(
              color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.bold)),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  const SectionHeader(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Text(title,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
              color: kSub, letterSpacing: 0.5)),
    );
  }
}

class RdDivider extends StatelessWidget {
  const RdDivider({super.key});
  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, thickness: 1, color: kDivider);
}
