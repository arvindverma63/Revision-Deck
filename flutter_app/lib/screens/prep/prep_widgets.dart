import 'package:flutter/material.dart';
import '../../app_theme.dart';
import '../../services/progress_service.dart';
import '../../widgets/animations.dart';
import '../../widgets/celebrations.dart';
import '../../widgets/pro_widgets.dart';
import 'achievements_screen.dart';
import 'daily_quiz_screen.dart';
import 'insights_screen.dart';
import 'study_plan_screen.dart';
import 'syllabus_screen.dart';
import 'mock_screens.dart';
import 'notes_to_deck_screen.dart';
import 'question_paper_screen.dart';

String fmtDuration(int sec) {
  final s = sec < 0 ? 0 : sec;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, r = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(r)}' : '${two(m)}:${two(r)}';
}

String fmtMinutes(int sec) {
  if (sec < 60) return '${sec}s';
  final m = (sec / 60).round();
  return m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '$m min';
}

Color accuracyColor(int pct) => pct >= 75 ? kSuccess : (pct >= 50 ? kWarning : kDanger);

/// Rounded white card used across the prep screens.
class PrepCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  const PrepCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.fromLTRB(12, 0, 12, 12),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.divider),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  final String value;
  final String label;
  final Color? color;
  const StatTile(this.value, this.label, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text(value, style: tgStyle(18, w: FontWeight.w800, color: color ?? c.text)),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: tgStyle(11.5, color: c.sub)),
        ]),
      ),
    );
  }
}

/// Labelled accuracy bar (topic name, %, detail).
class AccuracyBar extends StatelessWidget {
  final String label;
  final int accuracy;
  final String detail;
  const AccuracyBar({super.key, required this.label, required this.accuracy, required this.detail});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final color = accuracyColor(accuracy);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: tgStyle(14, w: FontWeight.w600, color: c.text)),
          ),
          Text('$accuracy%', style: tgStyle(14, w: FontWeight.w700, color: color)),
        ]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: accuracy / 100,
            minHeight: 7,
            backgroundColor: c.bg,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        const SizedBox(height: 3),
        Text(detail, style: tgStyle(11.5, color: c.hint)),
      ]),
    );
  }
}

class _PrepTool {
  final String key;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final bool pro;
  final Widget Function() builder;
  const _PrepTool(this.key, this.icon, this.title, this.subtitle, this.colors, this.builder, {this.pro = false});
}

final _tools = <_PrepTool>[
  _PrepTool('syllabus', Icons.menu_book_outlined, 'My syllabus', 'Every topic with AI notes',
      const [Color(0xFF38BDF8), Color(0xFF0284C7)], () => const SyllabusScreen()),
  _PrepTool('achievements', Icons.emoji_events_outlined, 'Achievements', 'Your path, badges & XP',
      const [Color(0xFFFBBF24), Color(0xFFF97316)], () => const AchievementsScreen()),
  _PrepTool('mock', Icons.timer_outlined, 'Mock test', 'Timed, with score report',
      const [Color(0xFF60A5FA), Color(0xFF2563EB)], () => const MockHomeScreen()),
  _PrepTool('daily_quiz', Icons.newspaper_outlined, 'Daily quiz', 'Current affairs · UPSC/SSC',
      const [Color(0xFF34D399), Color(0xFF059669)], () => const DailyQuizScreen()),
  _PrepTool('insights', Icons.insights_outlined, 'Weak topics', 'Where you lose marks',
      const [Color(0xFFF87171), Color(0xFFDC2626)], () => const InsightsScreen()),
  _PrepTool('study_plan', Icons.event_note_outlined, 'Study plan', 'AI plan, renews weekly',
      const [Color(0xFFA78BFA), Color(0xFF7C3AED)], () => const StudyPlanScreen(), pro: true),
  _PrepTool('papers', Icons.description_outlined, 'Question paper', 'Print-ready PDF with OMR & key',
      const [Color(0xFF818CF8), Color(0xFF4F46E5)], () => const QuestionPaperScreen(), pro: true),
  _PrepTool('notes', Icons.document_scanner_outlined, 'Notes → cards', 'Photo or PDF to flashcards',
      const [Color(0xFF2DD4BF), Color(0xFF0D9488)], () => const NotesToDeckScreen()),
];

/// First visit to an exam-prep tool: animated "new feature explored" banner and Explorer progress.
void explorePrepTool(String key) {
  final t = _tools.where((t) => t.key == key).firstOrNull;
  if (t != null) exploreFeature(key, icon: t.icon, colors: t.colors);
}

/// Pulsing "NEW" tag for tools the student hasn't opened yet.
class _NewTag extends StatelessWidget {
  const _NewTag();

  @override
  Widget build(BuildContext context) => Pulse(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFF43F5E), Color(0xFFF97316)]),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text('NEW', style: tgStyle(9.5, w: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
        ),
      );
}

void openPrepTool(BuildContext context, Widget Function() builder) {
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => builder()));
}

/// Horizontal strip of exam-prep tools shown at the top of the Decks list.
class PrepStrip extends StatelessWidget {
  const PrepStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final progress = ProgressService.instance;
    return ListenableBuilder(
      listenable: progress,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
        child: Row(children: [
          Text('EXAM PREP', style: tgStyle(12.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
          const Spacer(),
          GestureDetector(
            onTap: () => openPrepTool(context, () => const PrepHubScreen()),
            child: Text('See all', style: tgStyle(13, w: FontWeight.w600, color: kPrimary)),
          ),
        ]),
      ),
      SizedBox(
        height: 118,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: _tools.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final t = _tools[i];
            return SizedBox(
              width: 138,
              child: Material(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => openPrepTool(context, t.builder),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.divider),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: t.colors),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(t.icon, color: Colors.white, size: 20),
                        ),
                        const Spacer(),
                        if (progress.loaded && !progress.explored.contains(t.key))
                          const _NewTag()
                        else if (t.pro)
                          const ProBadge(size: 9),
                      ]),
                      const Spacer(),
                      Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: tgStyle(14, w: FontWeight.w700, color: c.text)),
                      const SizedBox(height: 1),
                      Text(t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: tgStyle(11.5, color: c.sub, height: 1.25)),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 4),
    ]),
    );
  }
}

class PrepHubScreen extends StatelessWidget {
  const PrepHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      appBar: AppBar(title: const Text('Exam Prep')),
      body: ListenableBuilder(listenable: ProgressService.instance, builder: (context, _) => ListView(
        padding: EdgeInsets.fromLTRB(0, 12, 0, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          for (final t in _tools)
            PrepCard(
              onTap: () => openPrepTool(context, t.builder),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: t.colors),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(t.icon, color: Colors.white, size: 25),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(t.title, style: tgStyle(16, w: FontWeight.w700, color: c.text)),
                      if (t.pro) ...[const SizedBox(width: 8), const ProBadge()],
                      if (ProgressService.instance.loaded && !ProgressService.instance.explored.contains(t.key)) ...[
                        const SizedBox(width: 8),
                        const _NewTag(),
                      ],
                    ]),
                    const SizedBox(height: 2),
                    Text(t.subtitle, style: tgStyle(13, color: c.sub)),
                  ]),
                ),
                Icon(Icons.chevron_right, color: c.hint),
              ]),
            ),
          if (!isProUser)
            const ProUpsellCard(
              title: 'Go Pro from ₹33/month',
              body: 'Full mock tests, every weak topic, an AI study plan, voice doubts and more.',
              margin: EdgeInsets.fromLTRB(12, 4, 12, 0),
            ),
        ],
      )),
    );
  }
}
