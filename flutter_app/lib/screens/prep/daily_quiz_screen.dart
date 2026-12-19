import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../services/paper_pdf.dart';
import '../../services/progress_service.dart';
import '../../widgets/animations.dart';
import '../../widgets/celebrations.dart';
import '../../widgets/daily_quiz_prompt.dart' show kQuizDoneDay;
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'prep_widgets.dart';

/// Today's quiz for the student's exam, new every morning. Exams with a current-affairs section get questions from
/// the day's national news; others (GATE, JEE, NEET, CA…) get exam-level questions from their own syllabus.
class DailyQuizScreen extends StatefulWidget {
  const DailyQuizScreen({super.key});

  @override
  State<DailyQuizScreen> createState() => _DailyQuizScreenState();
}

class _DailyQuizScreenState extends State<DailyQuizScreen> {
  String get _exam => '${_d?['exam'] ?? ''}';
  bool get _news => _d?['kind'] != 'exam';
  String get _examName => '${_d?['exam_name'] ?? ''}';
  Map<String, dynamic>? _d;
  String? _error;
  bool _loading = true;
  final Map<int, int> _answers = {};
  bool _justFinished = false;
  Offset? _lastTap;

  @override
  void initState() {
    super.initState();
    _load();
    explorePrepTool('daily_quiz');
  }

  /// Every visible question answered: count the quiz once per day and exam, and celebrate.
  Future<void> _maybeFinish() async {
    final qs = (_d?['questions'] as List? ?? []);
    final picked = _answers;
    if (qs.isEmpty || picked.length < qs.length) return;
    final correct = picked.entries.where((e) => e.key < qs.length && (qs[e.key] as Map)['correct_option'] == e.value).length;
    final p = ProgressService.instance;
    if (!await p.markOnce('quiz:${_d?['date']}:$_exam')) return;
    await p.setFlag(kQuizDoneDay, ProgressService.today);
    final r = await p.quizFinished(correct: correct, total: qs.length);
    if (!mounted) return;
    setState(() => _justFinished = true);
    HapticFeedback.mediumImpact();
    showConfetti(context, count: correct == qs.length ? 120 : 70);
    await celebrate(context, r, at: Offset(MediaQuery.sizeOf(context).width / 2, MediaQuery.sizeOf(context).height * 0.45));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ApiService>().get('/quiz/daily');
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      if (mounted) {
        setState(() {
          if (d['date'] != _d?['date'] || d['exam'] != _d?['exam']) _answers.clear();
          _d = d;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final qs = (_d?['questions'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final picked = _answers;
    final correct = picked.entries.where((e) => e.key < qs.length && qs[e.key]['correct_option'] == e.value).length;
    final topics = (_d?['topics'] as List? ?? []).map((e) => '$e').toList();
    return Scaffold(
      appBar: AppBar(title: Text(_d == null ? 'Daily quiz' : (_news ? 'Daily current affairs' : 'Daily $_examName quiz')), actions: [
        if (qs.isNotEmpty)
          IconButton(
            tooltip: 'Download PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => openPaperPdf(
              context,
              PaperSpec(
                title: "${_news ? 'Current affairs quiz' : 'Daily practice quiz'} · ${_d?['date'] ?? ''}",
                exam: _examName.isEmpty ? _exam.toUpperCase() : _examName,
                subtitle: _news ? 'Daily current affairs from national news' : 'Exam-level questions from the $_examName syllabus',
                minutes: (qs.length * (_news ? 1.2 : 2.5)).ceil(),
                negative: (_d?['negative'] as num?)?.toDouble() ?? 0.25,
                marks: 2,
                sections: false,
              ),
              qs.map(PaperQuestion.fromJson).toList(),
            ),
          ),
      ]),
      body: Column(children: [
        Expanded(
          child: _loading
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    Text("Loading today's quiz…", style: tgStyle(14, color: c.sub)),
                  ]),
                )
              : _error != null
                  ? TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load the quiz", message: _error,
                      actionLabel: 'Try again', onAction: _load)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(0, 8, 0, 24 + MediaQuery.paddingOf(context).bottom),
                        children: [
                          PrepCard(
                            child: Row(children: [
                              Icon(_news ? Icons.newspaper_outlined : Icons.school_outlined, color: kSuccess, size: 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text("Today's quiz · ${_d?['date'] ?? ''}",
                                      style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                                  if (_examName.isNotEmpty)
                                    Text('For $_examName', style: tgStyle(12.5, w: FontWeight.w600, color: kPrimary)),
                                  Text(
                                    !_news
                                        ? (topics.isEmpty
                                            ? 'Exam-level questions from your syllabus. New topics every morning.'
                                            : 'Today: ${topics.join(', ')}. New topics every morning.')
                                        : _d?['source'] == 'gk'
                                            ? 'News was unavailable, so today is general studies.'
                                            : "From the last two days' national news. A new quiz every morning.",
                                    style: tgStyle(12.5, color: c.sub),
                                  ),
                                ]),
                              ),
                              Column(children: [
                                Text('$correct/${picked.length}', style: tgStyle(18, w: FontWeight.w800, color: kSuccess)),
                                Text('correct', style: tgStyle(11, color: c.sub)),
                              ]),
                            ]),
                          ),
                          for (var i = 0; i < qs.length; i++) _question(i, qs[i]),
                          if (_justFinished && qs.isNotEmpty) _doneCard(correct, qs.length),
                          if ((_d?['locked_count'] as num? ?? 0) > 0)
                            ProUpsellCard(
                              title: '${_d!['locked_count']} more questions today',
                              body: 'Pro unlocks the full daily quiz with explanations.',
                              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            ),
                        ],
                      ),
                    ),
        ),
      ]),
    );
  }

  Widget _question(int i, Map<String, dynamic> q) {
    final c = context.tg;
    final options = (q['options'] as List).map((e) => '$e').toList();
    final correct = (q['correct_option'] as num).toInt();
    final choice = _answers[i];
    final answered = choice != null;
    return PrepCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Q${i + 1}', style: tgStyle(13, w: FontWeight.w800, color: c.sub)),
          const SizedBox(width: 8),
          if ('${q['topic'] ?? ''}'.isNotEmpty)
            Flexible(
              child: Text('${q['topic']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: tgStyle(12, w: FontWeight.w600, color: kPrimary)),
            ),
        ]),
        const SizedBox(height: 6),
        Text('${q['question']}', style: tgStyle(15.5, w: FontWeight.w600, color: c.text, height: 1.4)),
        const SizedBox(height: 10),
        for (var o = 0; o < options.length; o++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: !answered
                  ? c.bg
                  : (o == correct
                      ? kSuccess.withValues(alpha: 0.12)
                      : (o == choice ? kDanger.withValues(alpha: 0.1) : c.bg)),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTapDown: (d) => _lastTap = d.globalPosition,
                onTap: answered
                    ? null
                    : () {
                        setState(() => _answers[i] = o);
                        if (o == correct) {
                          HapticFeedback.lightImpact();
                          final at = _lastTap;
                          if (at != null) showConfetti(context, at: at, count: 22, power: 0.45);
                        }
                        _maybeFinish();
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(children: [
                    Expanded(child: Text(options[o], style: tgStyle(14.5, color: c.text, height: 1.3))),
                    if (answered && o == correct) const Icon(Icons.check_circle, color: kSuccess, size: 20),
                    if (answered && o == choice && o != correct) const Icon(Icons.cancel, color: kDanger, size: 20),
                  ]),
                ),
              ),
            ),
          ),
        if (answered && '${q['explanation'] ?? ''}'.isNotEmpty)
          Text('💡 ${q['explanation']}', style: tgStyle(13.5, color: c.sub, height: 1.4)),
      ]),
    );
  }

  Widget _doneCard(int correct, int total) {
    final c = context.tg;
    final perfect = correct == total;
    final pct = (correct * 100 / total).round();
    return PopIn(
      child: PrepCard(
        child: Column(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: pct / 100),
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => SizedBox(
              width: 96,
              height: 96,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: v,
                    strokeWidth: 9,
                    strokeCap: StrokeCap.round,
                    backgroundColor: c.bg,
                    valueColor: AlwaysStoppedAnimation(accuracyColor(pct)),
                  ),
                ),
                Text('${(v * 100).round()}%', style: tgStyle(22, w: FontWeight.w800, color: c.text)),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Text(perfect ? 'Perfect score! 🎉' : (pct >= 60 ? 'Well done! 👏' : 'Quiz complete'),
              style: tgStyle(19, w: FontWeight.w800, color: c.text)),
          const SizedBox(height: 4),
          Text("$correct of $total right. Come back tomorrow for a new quiz and keep your streak going.",
              textAlign: TextAlign.center, style: tgStyle(13.5, color: c.sub, height: 1.4)),
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: ProgressService.instance,
            builder: (_, __) {
              final p = ProgressService.instance;
              return Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                _chip(Icons.local_fire_department_rounded, const Color(0xFFF97316), '${p.streak}-day streak'),
                _chip(Icons.bolt_rounded, const Color(0xFFF59E0B), '${p.xp} XP'),
                _chip(Icons.military_tech_rounded, const Color(0xFF7C3AED), 'Level ${p.level.level} · ${p.level.name}'),
              ]);
            },
          ),
        ]),
      ),
    );
  }

  Widget _chip(IconData icon, Color color, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(text, style: tgStyle(12.5, w: FontWeight.w700, color: color)),
        ]),
      );
}