import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/animations.dart';
import '../../widgets/chat_widgets.dart' show richMessage;
import '../../widgets/tg_widgets.dart';
import 'syllabus_screen.dart' show kSylColor, SylShimmer;

/// Choose how many questions and how hard. Pops {count, difficulty}.
class TestSetupSheet extends StatefulWidget {
  final String topic;
  const TestSetupSheet({super.key, required this.topic});

  @override
  State<TestSetupSheet> createState() => _TestSetupSheetState();
}

class _TestSetupSheetState extends State<TestSetupSheet> {
  int _count = 10;
  String _difficulty = 'medium';

  static const _levels = <(String, String, IconData)>[
    ('easy', 'Easy', Icons.sentiment_satisfied_alt_outlined),
    ('medium', 'Exam level', Icons.school_outlined),
    ('hard', 'Hard', Icons.local_fire_department_outlined),
    ('mixed', 'Mixed', Icons.shuffle_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Center(child: TgSheetHandle()),
          const SizedBox(height: 8),
          Text('Test yourself', style: tgStyle(19, w: FontWeight.w800, color: c.text)),
          const SizedBox(height: 2),
          Text(widget.topic, style: tgStyle(13.5, color: c.sub)),
          const SizedBox(height: 16),
          Text('QUESTIONS', style: tgStyle(11.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 5, label: Text('5')),
              ButtonSegment(value: 10, label: Text('10')),
              ButtonSegment(value: 15, label: Text('15')),
              ButtonSegment(value: 20, label: Text('20')),
            ],
            selected: {_count},
            onSelectionChanged: (s) => setState(() => _count = s.first),
          ),
          const SizedBox(height: 16),
          Text('DIFFICULTY', style: tgStyle(11.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (id, label, icon) in _levels)
              ChoiceChip(
                avatar: Icon(icon, size: 18, color: _difficulty == id ? Colors.white : c.sub),
                label: Text(label),
                selected: _difficulty == id,
                showCheckmark: false,
                selectedColor: kSylColor,
                labelStyle: tgStyle(13.5, w: FontWeight.w600, color: _difficulty == id ? Colors.white : c.text),
                onSelected: (_) => setState(() => _difficulty = id),
              ),
          ]),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => Navigator.pop(context, {'count': _count, 'difficulty': _difficulty}),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start test'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// AI practice test on one topic: one question per page, instant feedback with the explanation, then a score and a
/// review. Pops a summary of the mistakes when the student chooses "Add my mistakes to notes".
class TopicTestScreen extends StatefulWidget {
  final String topic;
  final String topicKey;
  final int count;
  final String difficulty;
  final String focus;
  const TopicTestScreen({
    super.key,
    required this.topic,
    required this.topicKey,
    required this.count,
    required this.difficulty,
    this.focus = '',
  });

  @override
  State<TopicTestScreen> createState() => _TopicTestScreenState();
}

class _TopicTestScreenState extends State<TopicTestScreen> {
  final _pages = PageController();
  List<Map<String, dynamic>>? _qs;
  String? _error;
  final Map<int, int> _answers = {};
  int _index = 0;
  bool _finished = false;
  final _started = DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _qs = null;
      _answers.clear();
      _index = 0;
      _finished = false;
    });
    try {
      final res = await context.read<ApiService>().post('/syllabus/test', {
        'topic_key': widget.topicKey,
        'count': widget.count,
        'difficulty': widget.difficulty,
        'focus': widget.focus,
      });
      final qs = ((res.data['data'] as Map)['questions'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      if (qs.isEmpty) {
        setState(() => _error = 'The AI could not make questions this time. Please try again.');
      } else {
        setState(() => _qs = qs);
        if (_pages.hasClients) _pages.jumpToPage(0);
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  List<String> _options(Map<String, dynamic> q) => (q['options'] as List? ?? []).map((e) => '$e').toList();
  int _correct(Map<String, dynamic> q) => (q['correct_option'] as num?)?.toInt() ?? 0;
  int get _score => _answers.entries.where((e) => e.value == _correct(_qs![e.key])).length;

  void _pick(int option) {
    if (_answers.containsKey(_index)) return;
    final right = option == _correct(_qs![_index]);
    right ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact();
    setState(() => _answers[_index] = option);
  }

  void _next() {
    if (_index + 1 >= _qs!.length) {
      setState(() => _finished = true);
      return;
    }
    _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  /// Wrong and skipped questions as notes text, for "Add my mistakes to notes".
  String _mistakesText() {
    final b = StringBuffer();
    var n = 0;
    for (var i = 0; i < _qs!.length; i++) {
      final q = _qs![i];
      if (_answers[i] == _correct(q)) continue;
      final opts = _options(q);
      final c = _correct(q);
      n++;
      b.writeln('$n. **${q['question']}**');
      b.writeln('• Answer: ${c < opts.length ? opts[c] : ''}');
      if ('${q['explanation'] ?? ''}'.isNotEmpty) b.writeln('• Why: ${q['explanation']}');
      b.writeln();
    }
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final qs = _qs;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        title: Text(_finished ? 'Your result' : widget.topic, maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: qs == null || _finished
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: (_index + (_answers.containsKey(_index) ? 1 : 0)) / qs.length),
                  duration: const Duration(milliseconds: 350),
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v,
                    minHeight: 4,
                    backgroundColor: c.divider,
                    valueColor: const AlwaysStoppedAnimation(kSylColor),
                  ),
                ),
              ),
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _error != null
            ? TgEmptyState(
                key: const ValueKey('err'),
                icon: Icons.quiz_outlined,
                title: 'Couldn\'t make your test',
                message: _error,
                actionLabel: 'Try again',
                onAction: _load,
              )
            : qs == null
                ? _loading(c)
                : _finished
                    ? _result(c, qs)
                    : PageView.builder(
                        key: const ValueKey('qs'),
                        controller: _pages,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: qs.length,
                        onPageChanged: (i) => setState(() => _index = i),
                        itemBuilder: (_, i) => _question(c, qs[i], i, qs.length),
                      ),
      ),
    );
  }

  Widget _loading(TgColors c) => ListView(
        key: const ValueKey('load'),
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: kSylColor)),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Making ${widget.count} questions on ${widget.topic}…',
                  style: tgStyle(13.5, color: c.sub, height: 1.35)),
            ),
          ]),
          const SizedBox(height: 18),
          const SylShimmer(height: 18, width: 90),
          const SizedBox(height: 12),
          const SylShimmer(height: 14),
          const SizedBox(height: 8),
          const SylShimmer(height: 14, width: 240),
          const SizedBox(height: 22),
          for (var i = 0; i < 4; i++) ...[
            const SylShimmer(height: 54, radius: 14),
            const SizedBox(height: 10),
          ],
        ],
      );

  Widget _question(TgColors c, Map<String, dynamic> q, int i, int total) {
    final opts = _options(q);
    final picked = _answers[i];
    final correct = _correct(q);
    final answered = picked != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      children: [
        Row(children: [
          Text('Question ${i + 1} of $total', style: tgStyle(13, w: FontWeight.w700, color: kSylColor)),
          const Spacer(),
          Text('Score $_score', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
        ]),
        const SizedBox(height: 10),
        FadeSlideIn(
          child: Text.rich(richMessage('${q['question']}', tgStyle(17, w: FontWeight.w600, color: c.text, height: 1.45))),
        ),
        const SizedBox(height: 18),
        for (var o = 0; o < opts.length; o++)
          FadeSlideIn(
            delay: Duration(milliseconds: 60 * o),
            child: _option(c, String.fromCharCode(65 + o), opts[o],
                state: !answered
                    ? 0
                    : o == correct
                        ? 1
                        : o == picked
                            ? 2
                            : 3,
                onTap: answered ? null : () => _pick(o)),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          child: !answered
              ? const SizedBox(width: double.infinity)
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: (picked == correct ? kSuccess : kDanger).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Icon(picked == correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
                            size: 20, color: picked == correct ? kSuccess : kDanger),
                        const SizedBox(width: 6),
                        Text(picked == correct ? 'Correct!' : 'Not quite',
                            style: tgStyle(14.5, w: FontWeight.w800, color: picked == correct ? kSuccess : kDanger)),
                      ]),
                      if ('${q['explanation'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text.rich(richMessage('${q['explanation']}', tgStyle(14, color: c.text, height: 1.45))),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _next,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    child: Text(i + 1 >= total ? 'See result' : 'Next question'),
                  ),
                ]),
        ),
      ],
    );
  }

  /// state: 0 open, 1 correct answer, 2 the student's wrong pick, 3 other option after answering.
  Widget _option(TgColors c, String letter, String text, {required int state, VoidCallback? onTap}) {
    final color = switch (state) { 1 => kSuccess, 2 => kDanger, _ => c.divider };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        decoration: BoxDecoration(
          color: state == 1
              ? kSuccess.withValues(alpha: 0.1)
              : state == 2
                  ? kDanger.withValues(alpha: 0.08)
                  : c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color, width: state == 1 || state == 2 ? 1.8 : 1),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              child: Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: state == 1 ? kSuccess : (state == 2 ? kDanger : c.bg),
                    shape: BoxShape.circle,
                  ),
                  child: state == 1
                      ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                      : state == 2
                          ? const Icon(Icons.close_rounded, size: 18, color: Colors.white)
                          : Text(letter, style: tgStyle(13.5, w: FontWeight.w800, color: c.sub)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(richMessage(text,
                      tgStyle(15, color: state == 3 ? c.sub : c.text, height: 1.35))),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _result(TgColors c, List<Map<String, dynamic>> qs) {
    final total = qs.length;
    final score = _score;
    final pct = total == 0 ? 0.0 : score / total;
    final color = pct >= 0.75 ? kSuccess : (pct >= 0.5 ? kWarning : kDanger);
    final wrong = [for (var i = 0; i < total; i++) if (_answers[i] != _correct(qs[i])) i];
    final mins = DateTime.now().difference(_started).inMinutes;
    return ListView(
      key: const ValueKey('result'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
      children: [
        Center(
          child: PopIn(
            child: SizedBox(
              width: 140,
              height: 140,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: pct),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: v,
                      strokeWidth: 10,
                      backgroundColor: c.divider,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${(v * 100).round()}%', style: tgStyle(30, w: FontWeight.w800, color: c.text)),
                    Text('$score / $total', style: tgStyle(13.5, color: c.sub)),
                  ]),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          pct >= 0.9
              ? 'Outstanding! You\'ve mastered this topic.'
              : pct >= 0.75
                  ? 'Great work. Revise the few you missed.'
                  : pct >= 0.5
                      ? 'Good start. Go through the mistakes below.'
                      : 'Keep going. Read the notes again, then retry.',
          textAlign: TextAlign.center,
          style: tgStyle(16, w: FontWeight.w700, color: c.text),
        ),
        const SizedBox(height: 4),
        Text('${widget.difficulty == 'medium' ? 'Exam level' : widget.difficulty[0].toUpperCase() + widget.difficulty.substring(1)}'
            ' · ${mins < 1 ? 'under a minute' : '$mins min'}',
            textAlign: TextAlign.center, style: tgStyle(13, color: c.sub)),
        const SizedBox(height: 20),
        if (wrong.isNotEmpty) ...[
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, _mistakesText()),
            icon: const Icon(Icons.note_add_outlined),
            label: Text('Add my ${wrong.length} mistake${wrong.length == 1 ? '' : 's'} to notes'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
          const SizedBox(height: 10),
        ],
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('New test'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Back to notes'),
            ),
          ),
        ]),
        if (wrong.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('REVIEW YOUR MISTAKES', style: tgStyle(12, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
          const SizedBox(height: 10),
          for (final i in wrong)
            FadeSlideIn(
              delay: Duration(milliseconds: 40 * wrong.indexOf(i).clamp(0, 10)),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.divider),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(richMessage('${i + 1}. ${qs[i]['question']}', tgStyle(14.5, w: FontWeight.w600, color: c.text, height: 1.4))),
                  const SizedBox(height: 8),
                  if (_answers[i] != null && _answers[i]! < _options(qs[i]).length)
                    Text('Your answer: ${_options(qs[i])[_answers[i]!]}', style: tgStyle(13.5, color: kDanger)),
                  if (_correct(qs[i]) < _options(qs[i]).length)
                    Text('Correct: ${_options(qs[i])[_correct(qs[i])]}',
                        style: tgStyle(13.5, w: FontWeight.w600, color: kSuccess)),
                  if ('${qs[i]['explanation'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text.rich(richMessage('${qs[i]['explanation']}', tgStyle(13.5, color: c.sub, height: 1.4))),
                  ],
                ]),
              ),
            ),
        ],
      ],
    );
  }
}
