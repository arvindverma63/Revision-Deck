import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_theme.dart';
import '../services/progress_service.dart';

/// App-wide navigator, so celebrations can show even after the screen that earned them has closed.
final appNavigatorKey = GlobalKey<NavigatorState>();

const _kConfettiColors = [
  Color(0xFF3B82F6), Color(0xFF10B981), Color(0xFFF59E0B), Color(0xFFEF4444),
  Color(0xFF8B5CF6), Color(0xFFEC4899), Color(0xFF06B6D4),
];

OverlayState? _overlay([BuildContext? context]) {
  if (context != null && context.mounted) {
    final o = Overlay.maybeOf(context, rootOverlay: true);
    if (o != null) return o;
  }
  return appNavigatorKey.currentState?.overlay;
}

bool _reduceMotion(BuildContext ctx) => MediaQuery.maybeDisableAnimationsOf(ctx) ?? false;

// ============================================================ Confetti

class _Particle {
  final double angle, speed, spin, size;
  final Color color;
  final bool round;
  _Particle(math.Random r, {double spread = math.pi * 2, double baseAngle = 0, double power = 1})
      : angle = baseAngle + (r.nextDouble() - 0.5) * spread,
        speed = (260 + r.nextDouble() * 420) * power,
        spin = (r.nextDouble() - 0.5) * 14,
        size = 5 + r.nextDouble() * 6,
        color = _kConfettiColors[r.nextInt(_kConfettiColors.length)],
        round = r.nextBool();
}

class _ConfettiPainter extends CustomPainter {
  final List<_Particle> parts;
  final Offset origin;
  final double t; // 0..1
  final double seconds;
  _ConfettiPainter(this.parts, this.origin, this.t, this.seconds) : super(repaint: null);

  @override
  void paint(Canvas canvas, Size size) {
    final s = t * seconds;
    final fade = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3);
    final paint = Paint();
    for (final p in parts) {
      // Drag slows the burst; gravity pulls it down.
      final travel = p.speed * (1 - math.exp(-2.2 * s)) / 2.2;
      final pos = origin + Offset(math.cos(p.angle) * travel, math.sin(p.angle) * travel + 260 * s * s);
      paint.color = p.color.withValues(alpha: fade.clamp(0, 1));
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * s);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2.4, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5), const Radius.circular(1.5)),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

class _ConfettiLayer extends StatefulWidget {
  final Offset? origin;
  final int count;
  final double power;
  final VoidCallback onDone;
  const _ConfettiLayer({this.origin, required this.count, required this.power, required this.onDone});

  @override
  State<_ConfettiLayer> createState() => _ConfettiLayerState();
}

class _ConfettiLayerState extends State<_ConfettiLayer> with SingleTickerProviderStateMixin {
  static const _seconds = 2.2;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))
    ..forward().whenComplete(widget.onDone);
  late final List<_Particle> _parts;

  @override
  void initState() {
    super.initState();
    final r = math.Random();
    // From a point: burst all around but mostly upward. Full screen: two side cannons.
    _parts = List.generate(
      widget.count,
      (_) => widget.origin != null
          ? _Particle(r, spread: math.pi * 1.6, baseAngle: -math.pi / 2, power: widget.power)
          : _Particle(r, spread: 0.9, baseAngle: r.nextBool() ? -math.pi / 3 : -math.pi * 2 / 3, power: widget.power * 1.5),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          if (widget.origin != null) {
            return CustomPaint(size: size, painter: _ConfettiPainter(_parts, widget.origin!, _c.value, _seconds));
          }
          // Side cannons from the bottom corners.
          final half = _parts.length ~/ 2;
          return Stack(children: [
            CustomPaint(size: size, painter: _ConfettiPainter(_parts.sublist(0, half), Offset(size.width * 0.1, size.height), _c.value, _seconds)),
            CustomPaint(size: size, painter: _ConfettiPainter(_parts.sublist(half), Offset(size.width * 0.9, size.height), _c.value, _seconds)),
          ]);
        },
      ),
    );
  }
}

/// Bursts confetti from [at] (global position), or from both bottom corners when null.
void showConfetti(BuildContext? context, {Offset? at, int count = 70, double power = 1}) {
  final overlay = _overlay(context);
  if (overlay == null || _reduceMotion(overlay.context)) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _ConfettiLayer(origin: at, count: count, power: power, onDone: () {
      if (entry.mounted) entry.remove();
    }),
  );
  overlay.insert(entry);
}

// ============================================================ "+5 XP" float

class _XpFloat extends StatefulWidget {
  final Offset at;
  final String text;
  final VoidCallback onDone;
  const _XpFloat({required this.at, required this.text, required this.onDone});

  @override
  State<_XpFloat> createState() => _XpFloatState();
}

class _XpFloatState extends State<_XpFloat> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final t = _c.value;
            final scale = t < 0.25 ? Curves.easeOutBack.transform(t / 0.25) : 1.0;
            return Stack(children: [
              Positioned(
                left: widget.at.dx - 40,
                top: widget.at.dy - 30 - 60 * Curves.easeOut.transform(t),
                width: 80,
                child: Opacity(
                  opacity: t < 0.7 ? 1 : (1 - (t - 0.7) / 0.3),
                  child: Transform.scale(
                    scale: scale,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFF97316)]),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: const Color(0xFFF97316).withValues(alpha: 0.4), blurRadius: 10)],
                        ),
                        child: Text(widget.text,
                            style: tgStyle(13, w: FontWeight.w800, color: Colors.white), maxLines: 1),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      );
}

void showXpFloat(BuildContext? context, Offset at, int xp) {
  if (xp <= 0) return;
  final overlay = _overlay(context);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _XpFloat(at: at, text: '+$xp XP', onDone: () {
    if (entry.mounted) entry.remove();
  }));
  overlay.insert(entry);
}

// ============================================================ Badge unlock / level up

class _Rays extends CustomPainter {
  final double turn;
  final Color color;
  _Rays(this.turn, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: c, radius: r));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(turn * math.pi * 2);
    const rays = 12;
    for (var i = 0; i < rays; i++) {
      final a = i * math.pi * 2 / rays;
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(math.cos(a - 0.12) * r, math.sin(a - 0.12) * r)
        ..lineTo(math.cos(a + 0.12) * r, math.sin(a + 0.12) * r)
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Rays old) => old.turn != turn;
}

/// Spinning light rays behind a popping badge.
class AnimatedBadge extends StatefulWidget {
  final IconData icon;
  final Color color;
  final double size;
  final bool rays;
  const AnimatedBadge({super.key, required this.icon, required this.color, this.size = 92, this.rays = true});

  @override
  State<AnimatedBadge> createState() => _AnimatedBadgeState();
}

class _AnimatedBadgeState extends State<AnimatedBadge> with TickerProviderStateMixin {
  late final _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _pop.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 2,
      height: s * 2,
      child: Stack(alignment: Alignment.center, children: [
        if (widget.rays)
          AnimatedBuilder(
            animation: _spin,
            builder: (_, __) => CustomPaint(size: Size(s * 2, s * 2), painter: _Rays(_spin.value, widget.color)),
          ),
        ScaleTransition(
          scale: CurvedAnimation(parent: _pop, curve: Curves.elasticOut),
          child: RotationTransition(
            turns: Tween(begin: -0.08, end: 0.0).animate(CurvedAnimation(parent: _pop, curve: Curves.easeOutBack)),
            child: Container(
              width: s,
              height: s,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color.lerp(widget.color, Colors.white, 0.25)!, widget.color],
                ),
                border: Border.all(color: Colors.white, width: 4),
                boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.5), blurRadius: 24, spreadRadius: 2)],
              ),
              child: Icon(widget.icon, color: Colors.white, size: s * 0.5),
            ),
          ),
        ),
      ]),
    );
  }
}

Future<void> _showRewardDialog({
  required String kicker,
  required String title,
  required String body,
  required IconData icon,
  required Color color,
  String? extra,
}) async {
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;
  HapticFeedback.mediumImpact();
  showConfetti(nav.context, count: 90);
  await showGeneralDialog<void>(
    context: nav.context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 320),
    transitionBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: child),
    ),
    pageBuilder: (ctx, _, __) {
      final c = ctx.tg;
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: math.min(340, MediaQuery.sizeOf(ctx).width - 48),
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBadge(icon: icon, color: color),
              Text(kicker.toUpperCase(), style: tgStyle(12, w: FontWeight.w800, color: color, letterSpacing: 1.4)),
              const SizedBox(height: 4),
              Text(title, textAlign: TextAlign.center, style: tgStyle(23, w: FontWeight.w800, color: c.text)),
              const SizedBox(height: 6),
              Text(body, textAlign: TextAlign.center, style: tgStyle(14, color: c.sub, height: 1.35)),
              if (extra != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                  child: Text(extra, style: tgStyle(13, w: FontWeight.w700, color: color)),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size.fromHeight(48)),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Awesome!'),
                ),
              ),
            ]),
          ),
        ),
      );
    },
  );
}

Future<void> showAchievementUnlocked(Achievement a) => _showRewardDialog(
      kicker: 'Achievement unlocked',
      title: a.title,
      body: a.description,
      icon: a.icon,
      color: a.color,
      extra: '${ProgressService.instance.unlocked.length} of ${kAchievements.length} badges',
    );

Future<void> showLevelUp(PathLevel l) => _showRewardDialog(
      kicker: 'Level ${l.level} reached',
      title: l.name,
      body: 'You moved up your learning path. Keep going!',
      icon: l.icon,
      color: const Color(0xFF7C3AED),
      extra: '${ProgressService.instance.xp} XP',
    );

/// Shows what an action earned: a "+XP" float at [at], then any level-up and badges, one after another.
Future<void> celebrate(BuildContext? context, ProgressResult? r, {Offset? at}) async {
  if (r == null || r.isEmpty) return;
  if (at != null) showXpFloat(context, at, r.xp);
  if (r.levelUp == null && r.unlocked.isEmpty) return;
  await Future.delayed(const Duration(milliseconds: 500));
  if (r.levelUp != null) await showLevelUp(r.levelUp!);
  for (final a in r.unlocked) {
    await showAchievementUnlocked(a);
  }
}

/// Global centre of a widget, for confetti and "+XP" floats.
Offset? centerOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(box.size.center(Offset.zero));
}

// ============================================================ New feature banner

class _FeatureBanner extends StatefulWidget {
  final String title;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onDone;
  const _FeatureBanner({required this.title, required this.icon, required this.colors, required this.onDone});

  @override
  State<_FeatureBanner> createState() => _FeatureBannerState();
}

class _FeatureBannerState extends State<_FeatureBanner> with TickerProviderStateMixin {
  late final _slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 450))..forward();
  late final _shine = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _hide = Timer(const Duration(milliseconds: 3000), _close);
  }

  Future<void> _close() async {
    _hide?.cancel();
    if (!mounted) return;
    await _slide.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _slide.dispose();
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ProgressService.instance;
    final explored = p.explored.length.clamp(0, 5);
    return Positioned(
      left: 12,
      right: 12,
      top: MediaQuery.paddingOf(context).top + 8,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -1.6), end: Offset.zero)
            .animate(CurvedAnimation(parent: _slide, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn)),
        child: GestureDetector(
          onTap: _close,
          onVerticalDragEnd: (_) => _close(),
          child: Material(
            elevation: 10,
            shadowColor: widget.colors.last.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Container(
              decoration: BoxDecoration(gradient: LinearGradient(colors: widget.colors)),
              child: Stack(children: [
                // Light sweep across the banner.
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _shine,
                    builder: (_, __) => FractionalTranslation(
                      translation: Offset(-1 + _shine.value * 2.4, 0),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            Colors.white.withValues(alpha: 0),
                            Colors.white.withValues(alpha: 0.25),
                            Colors.white.withValues(alpha: 0),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                  child: Row(children: [
                    ScaleTransition(
                      scale: CurvedAnimation(parent: _slide, curve: const Interval(0.3, 1, curve: Curves.elasticOut)),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                        child: Icon(widget.icon, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text('✨ New feature explored', style: tgStyle(11.5, w: FontWeight.w700, color: Colors.white70)),
                        Text(widget.title, style: tgStyle(16, w: FontWeight.w800, color: Colors.white)),
                        const SizedBox(height: 5),
                        Row(children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: (explored - 1).clamp(0, 5) / 5, end: explored / 5),
                                duration: const Duration(milliseconds: 900),
                                curve: Curves.easeOutCubic,
                                builder: (_, v, __) => LinearProgressIndicator(
                                  value: v,
                                  minHeight: 5,
                                  backgroundColor: Colors.white24,
                                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('Explorer $explored/5', style: tgStyle(11, w: FontWeight.w700, color: Colors.white)),
                        ]),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                      child: Text('+${Xp.explore} XP', style: tgStyle(12, w: FontWeight.w800, color: widget.colors.last)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Call when the student opens a feature; the first time it shows an animated banner (and any badge).
Future<void> exploreFeature(String key, {required IconData icon, required List<Color> colors}) async {
  final r = await ProgressService.instance.explore(key);
  if (r == null) return;
  final overlay = _overlay();
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _FeatureBanner(
      title: kExplorableFeatures[key] ?? key,
      icon: icon,
      colors: colors,
      onDone: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  await Future.delayed(const Duration(milliseconds: 450)); // let the screen transition finish
  overlay.insert(entry);
  if (r.unlocked.isNotEmpty || r.levelUp != null) {
    await Future.delayed(const Duration(milliseconds: 1600));
    await celebrate(null, ProgressResult(unlocked: r.unlocked, levelUp: r.levelUp));
  }
}
