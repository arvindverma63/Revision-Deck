import 'dart:math' as math;
import 'dart:ui' show PathMetric;
import 'package:flutter/material.dart';
import '../../app_theme.dart';
import '../../services/progress_service.dart';
import '../../widgets/animations.dart';
import '../../widgets/celebrations.dart';
import 'prep_widgets.dart';

const _kPathColor = Color(0xFF7C3AED);

/// Learning path (levels by XP), streak and badges.
class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  @override
  void initState() {
    super.initState();
    ProgressService.instance.load();
    explorePrepTool('achievements');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Achievements')),
      body: ListenableBuilder(
        listenable: ProgressService.instance,
        builder: (context, _) {
          final p = ProgressService.instance;
          return ListView(
            padding: EdgeInsets.fromLTRB(0, 12, 0, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              FadeSlideIn(child: _LevelHeader(p: p)),
              _section('Your path', '${p.level.level} of ${kPath.length} levels'),
              FadeSlideIn(delay: const Duration(milliseconds: 120), child: _LearningPath(p: p)),
              _section('Badges', '${p.unlocked.length} of ${kAchievements.length} earned'),
              _BadgeGrid(p: p),
              _section('How to earn XP', null),
              const _XpGuide(),
            ],
          );
        },
      ),
    );
  }

  Widget _section(String title, String? trailing) {
    final c = context.tg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Row(children: [
        Text(title.toUpperCase(), style: tgStyle(12.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
        const Spacer(),
        if (trailing != null) Text(trailing, style: tgStyle(12.5, w: FontWeight.w600, color: c.hint)),
      ]),
    );
  }
}

// ============================================================ Header

class _LevelHeader extends StatelessWidget {
  final ProgressService p;
  const _LevelHeader({required this.p});

  @override
  Widget build(BuildContext context) {
    final next = p.nextLevel;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9), Color(0xFF4C1D95)]),
        boxShadow: [BoxShadow(color: _kPathColor.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Pulse(
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
              ),
              child: Icon(p.level.icon, color: Colors.white, size: 30),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('LEVEL ${p.level.level}', style: tgStyle(12, w: FontWeight.w800, color: Colors.white70, letterSpacing: 1.2)),
              Text(p.level.name, style: tgStyle(24, w: FontWeight.w800, color: Colors.white)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: p.xp),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Text('$v', style: tgStyle(26, w: FontWeight.w800, color: Colors.white)),
            ),
            Text('XP', style: tgStyle(12, w: FontWeight.w700, color: Colors.white70)),
          ]),
        ]),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: p.levelProgress),
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => LinearProgressIndicator(
              value: v,
              minHeight: 10,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation(Color(0xFFFBBF24)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          next == null ? 'You reached the top of the path. Legend!' : '${next.xp - p.xp} XP to Level ${next.level} · ${next.name}',
          style: tgStyle(12.5, w: FontWeight.w600, color: Colors.white),
        ),
        const SizedBox(height: 14),
        Row(children: [
          _pill(Icons.local_fire_department_rounded, '${p.streak}', p.streak == 1 ? 'day streak' : 'days streak'),
          const SizedBox(width: 8),
          _pill(Icons.emoji_events_rounded, '${p.unlocked.length}/${kAchievements.length}', 'badges'),
          const SizedBox(width: 8),
          _pill(Icons.explore_rounded, '${p.explored.length}/${kExplorableFeatures.length}', 'explored'),
        ]),
      ]),
    );
  }

  Widget _pill(IconData icon, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 16, color: const Color(0xFFFBBF24)),
              const SizedBox(width: 4),
              Text(value, style: tgStyle(15, w: FontWeight.w800, color: Colors.white)),
            ]),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(11, color: Colors.white70)),
          ]),
        ),
      );
}

// ============================================================ Path

class _LearningPath extends StatefulWidget {
  final ProgressService p;
  const _LearningPath({required this.p});

  @override
  State<_LearningPath> createState() => _LearningPathState();
}

class _LearningPathState extends State<_LearningPath> with TickerProviderStateMixin {
  static const _spacing = 104.0;
  static const _node = 58.0;
  static const _xs = [0.5, 0.78, 0.5, 0.22]; // winding pattern across the width

  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _draw.dispose();
    _pulse.dispose();
    super.dispose();
  }

  List<Offset> _points(double width) => [
        for (var i = 0; i < kPath.length; i++) Offset(width * _xs[i % _xs.length], 50 + i * _spacing),
      ];

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final current = widget.p.level.level - 1;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: c.divider)),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final pts = _points(w);
        final height = pts.last.dy + 70;
        return SizedBox(
          height: height,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _draw,
                builder: (_, __) => CustomPaint(
                  painter: _PathPainter(
                    points: pts,
                    reached: current + widget.p.levelProgress,
                    drawn: Curves.easeInOutCubic.transform(_draw.value),
                    track: c.divider,
                  ),
                ),
              ),
            ),
            for (var i = 0; i < kPath.length; i++) ..._nodeWidgets(i, pts[i], current, w),
          ]),
        );
      }),
    );
  }

  List<Widget> _nodeWidgets(int i, Offset at, int current, double width) {
    final c = context.tg;
    final l = kPath[i];
    final done = i < current;
    final here = i == current;
    final color = done || here ? _kPathColor : c.hint;
    final labelLeft = at.dx > width / 2;
    final delay = Duration(milliseconds: 150 + i * 110);
    return [
      if (here)
        Positioned(
          left: at.dx - _node,
          top: at.dy - _node,
          width: _node * 2,
          height: _node * 2,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) => Center(
                child: Container(
                  width: _node * (1 + 0.7 * _pulse.value),
                  height: _node * (1 + 0.7 * _pulse.value),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _kPathColor.withValues(alpha: 0.28 * (1 - _pulse.value)),
                  ),
                ),
              ),
            ),
          ),
        ),
      Positioned(
        left: at.dx - _node / 2,
        top: at.dy - _node / 2,
        width: _node,
        height: _node,
        child: PopIn(
          delay: delay,
          child: GestureDetector(
            onTap: () => _showLevel(l, done || here),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: done || here
                    ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [Color(0xFFA78BFA), Color(0xFF6D28D9)])
                    : null,
                color: done || here ? null : c.bg,
                border: Border.all(color: here ? const Color(0xFFFBBF24) : (done ? Colors.white : c.divider), width: here ? 4 : 3),
                boxShadow: done || here ? [BoxShadow(color: _kPathColor.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))] : null,
              ),
              child: Icon(done ? Icons.check_rounded : (here ? l.icon : Icons.lock_rounded),
                  color: done || here ? Colors.white : c.hint, size: done ? 28 : 24),
            ),
          ),
        ),
      ),
      Positioned(
        top: at.dy - 22,
        left: labelLeft ? 12 : at.dx + _node / 2 + 12,
        right: labelLeft ? width - at.dx + _node / 2 + 12 : 12,
        child: FadeSlideIn(
          delay: delay,
          offset: Offset(labelLeft ? -0.1 : 0.1, 0),
          child: Column(
            crossAxisAlignment: labelLeft ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (here)
                Container(
                  margin: const EdgeInsets.only(bottom: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFFFBBF24), borderRadius: BorderRadius.circular(6)),
                  child: Text('YOU ARE HERE', style: tgStyle(9.5, w: FontWeight.w800, color: const Color(0xFF78350F))),
                ),
              Text('Level ${l.level} · ${l.name}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: tgStyle(14, w: FontWeight.w700, color: done || here ? c.text : c.sub)),
              Text(done ? 'Completed' : '${l.xp} XP', style: tgStyle(12, color: done ? kSuccess : color)),
            ],
          ),
        ),
      ),
    ];
  }

  void _showLevel(PathLevel l, bool reached) {
    final p = widget.p;
    showTgSheet(
      context,
      icon: l.icon,
      color: reached ? _kPathColor : context.tg.hint,
      title: 'Level ${l.level} · ${l.name}',
      body: reached
          ? 'You reached this level. ${p.nextLevel == null ? '' : 'Next: ${p.nextLevel!.name} at ${p.nextLevel!.xp} XP.'}'
          : 'Reach ${l.xp} XP to unlock. You need ${l.xp - p.xp} more XP.',
    );
  }
}

class _PathPainter extends CustomPainter {
  final List<Offset> points;
  final double reached; // index along nodes, e.g. 2.4 = 40% from node 2 to node 3
  final double drawn; // entrance animation 0..1
  final Color track;
  _PathPainter({required this.points, required this.reached, required this.drawn, required this.track});

  Path _build() {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final midY = (a.dy + b.dy) / 2;
      path.cubicTo(a.dx, midY, b.dx, midY, b.dx, b.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _build();
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final PathMetric m = metrics.first;

    // Dashed track for the whole path.
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    for (double d = 0; d < m.length; d += 22) {
      canvas.drawPath(m.extractPath(d, math.min(d + 11, m.length)), trackPaint);
    }

    // Progress: length up to the "reached" point, drawn in with the entrance animation.
    final segs = points.length - 1;
    final frac = (reached / segs).clamp(0.0, 1.0);
    final len = m.length * frac * drawn;
    if (len <= 0) return;
    final progress = m.extractPath(0, len);
    final glow = Paint()
      ..color = _kPathColor.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;
    final line = Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0xFFA78BFA), Color(0xFF7C3AED), Color(0xFFF59E0B)])
          .createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(progress, glow);
    canvas.drawPath(progress, line);
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.drawn != drawn || old.reached != reached || old.track != track;
}

// ============================================================ Badges

class _BadgeGrid extends StatelessWidget {
  final ProgressService p;
  const _BadgeGrid({required this.p});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth > 520 ? 4 : 3;
        final w = (box.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < kAchievements.length; i++)
            SizedBox(
              width: w,
              child: PopIn(delay: Duration(milliseconds: 80 + i * 50), child: _BadgeTile(a: kAchievements[i], p: p)),
            ),
        ]);
      }),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  final Achievement a;
  final ProgressService p;
  const _BadgeTile({required this.a, required this.p});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final got = p.unlocked.contains(a.id);
    final n = math.min(p.count(a.counter), a.goal);
    return Material(
      color: got ? a.color.withValues(alpha: 0.08) : c.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => got
            ? showAchievementUnlocked(a)
            : showTgSheet(context, icon: a.icon, color: c.hint, title: a.title, body: '${a.description}.\nProgress: $n / ${a.goal}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: got ? a.color.withValues(alpha: 0.4) : c.divider),
          ),
          child: Column(children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: got ? LinearGradient(colors: [Color.lerp(a.color, Colors.white, 0.3)!, a.color]) : null,
                color: got ? null : c.bg,
                boxShadow: got ? [BoxShadow(color: a.color.withValues(alpha: 0.35), blurRadius: 10)] : null,
              ),
              child: Icon(got ? a.icon : Icons.lock_outline_rounded, color: got ? Colors.white : c.hint, size: 26),
            ),
            const SizedBox(height: 8),
            Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                style: tgStyle(12.5, w: FontWeight.w700, color: got ? c.text : c.sub)),
            const SizedBox(height: 6),
            if (got)
              Text('Earned', style: tgStyle(11, w: FontWeight.w700, color: a.color))
            else
              Column(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: n / a.goal,
                    minHeight: 5,
                    backgroundColor: c.bg,
                    valueColor: AlwaysStoppedAnimation(a.color),
                  ),
                ),
                const SizedBox(height: 3),
                Text('$n / ${a.goal}', style: tgStyle(10.5, color: c.hint)),
              ]),
          ]),
        ),
      ),
    );
  }
}

class _XpGuide extends StatelessWidget {
  const _XpGuide();

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    const rows = [
      (Icons.newspaper_rounded, 'Finish the daily quiz', '+${Xp.quizDone} XP, +${Xp.quizAnswer} per right answer'),
      (Icons.verified_rounded, 'Perfect quiz score', '+${Xp.perfectBonus} XP bonus'),
      (Icons.task_alt_rounded, 'Tick a study-plan task', '+${Xp.task} XP'),
      (Icons.wb_sunny_rounded, "Finish a whole day's plan", '+${Xp.dayDone} XP bonus'),
      (Icons.timer_rounded, 'Finish a mock test', '+${Xp.mock} XP'),
      (Icons.explore_rounded, 'Try a new feature', '+${Xp.explore} XP'),
    ];
    return PrepCard(
      child: Column(children: [
        for (final (icon, what, xp) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Icon(icon, size: 20, color: _kPathColor),
              const SizedBox(width: 12),
              Expanded(child: Text(what, style: tgStyle(14, color: c.text))),
              Text(xp, style: tgStyle(12.5, w: FontWeight.w700, color: const Color(0xFFF59E0B))),
            ]),
          ),
        const SizedBox(height: 4),
        Text('Study at least once a day to keep your streak. Progress is saved on this phone.',
            style: tgStyle(12, color: c.hint)),
      ]),
    );
  }
}

/// Small info sheet for a level or a locked badge.
void showTgSheet(BuildContext context,
    {required IconData icon, required Color color, required String title, required String body}) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          PopIn(child: AnimatedBadge(icon: icon, color: color, size: 64, rays: false)),
          Text(title, textAlign: TextAlign.center, style: tgStyle(19, w: FontWeight.w800, color: ctx.tg.text)),
          const SizedBox(height: 6),
          Text(body, textAlign: TextAlign.center, style: tgStyle(14, color: ctx.tg.sub, height: 1.4)),
        ]),
      ),
    ),
  );
}
