import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../screens/prep/daily_quiz_screen.dart';
import '../services/progress_service.dart';
import 'animations.dart';

const kQuizPromptOff = 'rd_quiz_prompt_off';
const kQuizPromptDay = 'rd_quiz_prompt_day';
const kQuizDoneDay = 'rd_quiz_done_day';

/// Once a day, when the app opens, invites the student to today's quiz with an animated card.
/// Skipped if they already did today's quiz, already saw the card today, or turned it off.
Future<void> maybeShowDailyQuizPrompt(BuildContext context) async {
  final p = ProgressService.instance;
  await p.load();
  final today = ProgressService.today;
  if (await p.getFlag(kQuizPromptOff) == '1') return;
  if (await p.getFlag(kQuizPromptDay) == today) return;
  if (await p.getFlag(kQuizDoneDay) == today) return;
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return; // something else is on screen
  await p.setFlag(kQuizPromptDay, today);
  if (!context.mounted) return;
  final start = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.5),
    transitionDuration: const Duration(milliseconds: 520),
    transitionBuilder: (_, a, __, child) {
      final curve = CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: const Interval(0, 0.5)),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(curve),
          child: ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(curve), child: child),
        ),
      );
    },
    pageBuilder: (ctx, _, __) => const _DailyQuizCard(),
  );
  if (start == true && context.mounted) {
    final exam = await p.getFlag('rd_quiz_exam');
    if (!context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => DailyQuizScreen(initialExam: exam)));
  }
}

class _DailyQuizCard extends StatefulWidget {
  const _DailyQuizCard();

  @override
  State<_DailyQuizCard> createState() => _DailyQuizCardState();
}

class _DailyQuizCardState extends State<_DailyQuizCard> with TickerProviderStateMixin {
  late final _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);
  late final _shine = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  static const _top = Color(0xFF10B981);
  static const _bottom = Color(0xFF0F766E);

  @override
  void dispose() {
    _float.dispose();
    _shine.dispose();
    super.dispose();
  }

  String get _date {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const d = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final n = DateTime.now();
    return '${d[n.weekday - 1]}, ${n.day} ${m[n.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final p = ProgressService.instance;
    final width = math.min(360.0, MediaQuery.sizeOf(context).width - 40);
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: width,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [BoxShadow(color: _bottom.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 12))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // ---- Animated header ----
            SizedBox(
              height: 170,
              child: Stack(children: [
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_top, _bottom]),
                    ),
                  ),
                ),
                // Drifting soft circles.
                AnimatedBuilder(
                  animation: _float,
                  builder: (_, __) {
                    final t = _float.value;
                    return Stack(children: [
                      Positioned(left: -30 + 10 * t, top: -40, child: _blob(130, 0.12)),
                      Positioned(right: -20 - 12 * t, bottom: -50 + 8 * t, child: _blob(150, 0.10)),
                      Positioned(right: 40, top: 22 + 6 * t, child: _sparkle(14, 0.9)),
                      Positioned(left: 46, bottom: 34 - 6 * t, child: _sparkle(10, 0.7)),
                      Positioned(left: width * 0.62, top: 70 - 8 * t, child: _sparkle(8, 0.6)),
                    ]);
                  },
                ),
                // Light sweep.
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _shine,
                    builder: (_, __) => FractionalTranslation(
                      translation: Offset(-1.2 + _shine.value * 2.8, 0),
                      child: Transform.rotate(
                        angle: 0.35,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                              Colors.white.withValues(alpha: 0),
                              Colors.white.withValues(alpha: 0.18),
                              Colors.white.withValues(alpha: 0),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Floating icon.
                Center(
                  child: AnimatedBuilder(
                    animation: _float,
                    builder: (_, child) => Transform.translate(
                      offset: Offset(0, -6 + 12 * Curves.easeInOut.transform(_float.value)),
                      child: child,
                    ),
                    child: PopIn(
                      delay: const Duration(milliseconds: 250),
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))],
                        ),
                        child: const Icon(Icons.newspaper_rounded, size: 44, color: _bottom),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                    child: Text('DAILY QUIZ', style: tgStyle(11, w: FontWeight.w800, color: Colors.white, letterSpacing: 1.2)),
                  ),
                ),
                Positioned(
                  right: 6,
                  top: 6,
                  child: IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ),
              ]),
            ),
            // ---- Body ----
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 10),
              child: Column(children: [
                FadeSlideIn(
                  delay: const Duration(milliseconds: 200),
                  child: Text(_date, style: tgStyle(12.5, w: FontWeight.w700, color: _top)),
                ),
                const SizedBox(height: 4),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 260),
                  child: Text("Today's quiz is ready", textAlign: TextAlign.center,
                      style: tgStyle(22, w: FontWeight.w800, color: c.text)),
                ),
                const SizedBox(height: 6),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 320),
                  child: Text("Current-affairs questions from the last two days' news. Takes about 5 minutes.",
                      textAlign: TextAlign.center, style: tgStyle(13.5, color: c.sub, height: 1.4)),
                ),
                const SizedBox(height: 14),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 380),
                  child: Row(children: [
                    _stat(Icons.local_fire_department_rounded, const Color(0xFFF97316),
                        p.streak > 0 ? '${p.streak}-day' : 'Start', p.streak > 0 ? 'streak' : 'a streak'),
                    const SizedBox(width: 8),
                    _stat(Icons.bolt_rounded, const Color(0xFFF59E0B), 'Up to +40', 'XP'),
                    const SizedBox(width: 8),
                    _stat(Icons.military_tech_rounded, const Color(0xFF7C3AED), 'Level ${p.level.level}', p.level.name),
                  ]),
                ),
                const SizedBox(height: 16),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 440),
                  child: Pulse(
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _top,
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () => Navigator.of(context).pop(true),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text('Start quiz', style: tgStyle(16, w: FontWeight.w700, color: Colors.white)),
                      ),
                    ),
                  ),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Maybe later')),
                  Text('·', style: tgStyle(14, color: c.hint)),
                  TextButton(
                    onPressed: () {
                      ProgressService.instance.setFlag(kQuizPromptOff, '1');
                      Navigator.of(context).pop(false);
                    },
                    child: Text("Don't show daily", style: tgStyle(13.5, color: c.sub)),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _blob(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
      );

  Widget _sparkle(double size, double alpha) =>
      Icon(Icons.auto_awesome, size: size, color: Colors.white.withValues(alpha: alpha));

  Widget _stat(IconData icon, Color color, String value, String label) {
    final c = context.tg;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 2),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(13, w: FontWeight.w800, color: c.text)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(11, color: c.sub)),
        ]),
      ),
    );
  }
}
