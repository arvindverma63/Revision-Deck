import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../services/paper_pdf.dart';
import '../../services/progress_service.dart';
import '../../widgets/celebrations.dart';
import '../../widgets/chat_widgets.dart' show formatDay;
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'prep_widgets.dart';

const _letters = ['A', 'B', 'C', 'D', 'E', 'F'];

// ─── Home: allowance, new test form, history ─────────────────────────────────

class MockHomeScreen extends StatefulWidget {
  /// Pre-filled from a study-plan task (daily topic quiz or weekly test).
  final String? initialTopic;
  final int? initialCount;
  const MockHomeScreen({super.key, this.initialTopic, this.initialCount});

  @override
  State<MockHomeScreen> createState() => _MockHomeScreenState();
}

class _MockHomeScreenState extends State<MockHomeScreen> {
  final _topic = TextEditingController();
  List<Map<String, dynamic>> _tests = [];
  Map<String, dynamic> _allowance = {};
  bool _loading = true;
  String? _error;
  int _count = 10;
  double _negative = 0.25;
  bool _starting = false;

  @override
  void initState() {
    explorePrepTool('mock');
    super.initState();
    _topic.text = widget.initialTopic ?? '';
    _count = widget.initialCount ?? _count;
    _load();
  }

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<ApiService>().get('/mock/list');
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      if (!mounted) return;
      setState(() {
        _tests = (d['tests'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _allowance = Map<String, dynamic>.from(d['allowance'] as Map);
        _loading = false;
        _error = null;
        final maxQ = (_allowance['max_questions'] as num?)?.toInt() ?? 10;
        if (_count > maxQ) _count = maxQ;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
        _loading = false;
        _error = apiErrorMessage(e);
      });
      }
    }
  }

  bool get _pro => _allowance['is_pro'] == true;
  int get _maxQ => (_allowance['max_questions'] as num?)?.toInt() ?? 10;

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    final api = context.read<ApiService>();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(children: [
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 18),
            Expanded(child: Text('Preparing your $_count-question test…', style: tgStyle(15))),
          ]),
        ),
      ),
    );
    try {
      final res = await api.post('/mock/create', {
        'count': _count,
        'topic': _topic.text.trim(),
        'negative_mark': _negative,
      });
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MockTestScreen(test: data)));
      _load();
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      if (!await handleProError(context, e) && mounted) showTgSnack(context, apiErrorMessage(e));
      _load();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _openTest(Map<String, dynamic> t) async {
    final id = (t['id'] as num).toInt();
    final api = context.read<ApiService>();
    if (t['status'] == 'submitted') {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MockReportScreen(testId: id)));
      _load(); // a retake may have been started from the report
      return;
    }
    try {
      final res = await api.get('/mock/get', params: {'id': id});
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      if (!mounted) return;
      if (data['status'] == 'submitted') {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MockReportScreen(report: data)));
      } else {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MockTestScreen(test: data)));
      }
      _load();
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final remaining = (_allowance['remaining'] as num?)?.toInt() ?? 0;
    final limit = (_allowance['limit'] as num?)?.toInt() ?? 1;
    final period = (_allowance['period'] ?? 'week').toString();
    return Scaffold(
      appBar: AppBar(title: const Text('Mock tests')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load", message: _error,
                  actionLabel: 'Try again', onAction: () { setState(() => _loading = true); _load(); })
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(0, 12, 0, 24 + MediaQuery.paddingOf(context).bottom),
                    children: [
                      PrepCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text('New test', style: tgStyle(17, w: FontWeight.w700, color: c.text)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: (remaining > 0 ? kSuccess : kDanger).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text('$remaining/$limit left this $period',
                                  style: tgStyle(12, w: FontWeight.w600, color: remaining > 0 ? kSuccess : kDanger)),
                            ),
                          ]),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _topic,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Topic (optional)',
                              hintText: 'Leave empty for full syllabus',
                              prefixIcon: Icon(Icons.topic_outlined),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text('Questions', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final n in const [10, 30, 50, 75, 100])
                              ChoiceChip(
                                label: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text('$n'),
                                  if (n > _maxQ) ...[
                                    const SizedBox(width: 4),
                                    const Icon(Icons.lock_outline_rounded, size: 14, color: kProGold),
                                  ],
                                ]),
                                selected: _count == n,
                                onSelected: (_) {
                                  if (n > _maxQ) {
                                    showProSheet(context, reason: 'Free mock tests have up to $_maxQ questions. Pro unlocks 30–100 question tests with a full report.');
                                    return;
                                  }
                                  setState(() => _count = n);
                                },
                              ),
                          ]),
                          const SizedBox(height: 14),
                          Text('Negative marking', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, children: [
                            for (final e in const [(0.0, 'None'), (0.25, '−¼'), (0.33, '−⅓')])
                              ChoiceChip(
                                label: Text(e.$2),
                                selected: _negative == e.$1,
                                onSelected: (_) => setState(() => _negative = e.$1),
                              ),
                          ]),
                          const SizedBox(height: 10),
                          Text('Time: ${fmtMinutes(_count * 72)} · 1 mark per correct answer',
                              style: tgStyle(12.5, color: c.hint)),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _starting || remaining <= 0
                                  ? (remaining <= 0 && !_pro
                                      ? () => showProSheet(context,
                                          reason: 'Free includes 1 mock test a week. Pro gives 5 tests a day.')
                                      : null)
                                  : _start,
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: Text(remaining <= 0
                                  ? (_pro ? 'Daily limit reached' : 'Get more tests with Pro')
                                  : 'Start test'),
                            ),
                          ),
                        ]),
                      ),
                      if (!_pro)
                        const ProUpsellCard(
                          title: 'Full-length tests & detailed report',
                          body: '30–100 questions, 5 tests a day, accuracy per topic, time per question and what to revise.',
                          margin: EdgeInsets.fromLTRB(12, 0, 12, 12),
                        ),
                      if (_tests.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                          child: Text('YOUR TESTS',
                              style: tgStyle(12.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
                        ),
                      for (final t in _tests) _historyRow(t),
                    ],
                  ),
                ),
    );
  }

  Widget _historyRow(Map<String, dynamic> t) {
    final c = context.tg;
    final done = t['status'] == 'submitted';
    final endsAt = DateTime.tryParse('${t['ends_at']}')?.toLocal();
    final expired = endsAt != null && endsAt.isBefore(DateTime.now());
    final topic = (t['topic'] ?? '').toString();
    final acc = (t['accuracy'] as num?)?.toInt();
    final created = DateTime.tryParse('${t['created_at']}')?.toLocal() ?? DateTime.now();
    return PrepCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => _openTest(t),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: (done ? accuracyColor(acc ?? 0) : kPrimary).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: done
              ? Text('${acc ?? 0}%', style: tgStyle(13.5, w: FontWeight.w800, color: accuracyColor(acc ?? 0)))
              : const Icon(Icons.hourglass_top_rounded, color: kPrimary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(topic.isNotEmpty ? topic : 'Full syllabus · ${t['exam']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(15, w: FontWeight.w600, color: c.text)),
              ),
              if (t['retake_of'] != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: kPrimary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('Retake', style: tgStyle(11, w: FontWeight.w600, color: kPrimary)),
                ),
              ],
            ]),
            const SizedBox(height: 2),
            Text(
              done
                  ? 'Score ${t['score']}/${t['max_score']} · ${t['correct']} right, ${t['wrong']} wrong · ${formatDay(created)}'
                  : (expired ? 'Time up · tap to submit and see results' : 'In progress · tap to resume'),
              style: tgStyle(12.5, color: done ? c.sub : kPrimary),
            ),
          ]),
        ),
        Icon(Icons.chevron_right, color: c.hint),
      ]),
    );
  }
}

// ─── Taking the test ────────────────────────────────────────────────────────

class MockTestScreen extends StatefulWidget {
  final Map<String, dynamic> test;
  const MockTestScreen({super.key, required this.test});

  @override
  State<MockTestScreen> createState() => _MockTestScreenState();
}

class _MockTestScreenState extends State<MockTestScreen> {
  late final int _id = (widget.test['id'] as num).toInt();
  late final List<Map<String, dynamic>> _qs =
      (widget.test['questions'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  late final DateTime _endsAt = DateTime.parse('${widget.test['ends_at']}').toLocal();
  final Map<int, int> _answers = {};
  final Map<int, int> _time = {};
  final Set<int> _marked = {};
  int _index = 0;
  int _left = 0;
  Timer? _timer;
  DateTime _shownAt = DateTime.now();
  bool _submitting = false;

  String get _prefsKey => 'mock_state_$_id';

  @override
  void initState() {
    super.initState();
    _left = _endsAt.difference(DateTime.now()).inSeconds;
    _restore();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left = _endsAt.difference(DateTime.now()).inSeconds);
      if (_left <= 0 && !_submitting) _submit(auto: true);
    });
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      setState(() {
        (m['a'] as Map).forEach((k, v) => _answers[int.parse('$k')] = (v as num).toInt());
        (m['t'] as Map).forEach((k, v) => _time[int.parse('$k')] = (v as num).toInt());
        _marked.addAll((m['m'] as List).map((e) => (e as num).toInt()));
        _index = ((m['i'] as num?)?.toInt() ?? 0).clamp(0, _qs.length - 1);
      });
    } catch (_) {}
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode({
      'a': _answers.map((k, v) => MapEntry('$k', v)),
      't': _time.map((k, v) => MapEntry('$k', v)),
      'm': _marked.toList(),
      'i': _index,
    }));
  }

  void _trackTime() {
    final now = DateTime.now();
    _time[_index] = (_time[_index] ?? 0) + now.difference(_shownAt).inSeconds;
    _shownAt = now;
  }

  void _go(int i) {
    if (i < 0 || i >= _qs.length) return;
    _trackTime();
    setState(() => _index = i);
    _persist();
  }

  void _choose(int opt) {
    setState(() {
      if (_answers[_index] == opt) {
        _answers.remove(_index);
      } else {
        _answers[_index] = opt;
      }
    });
    _persist();
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting) return;
    if (!auto) {
      final unanswered = _qs.length - _answers.length;
      final ok = await confirmTg(
        context,
        title: 'Submit test?',
        message: unanswered > 0
            ? 'You have $unanswered unanswered question${unanswered == 1 ? '' : 's'}. Submit anyway?'
            : 'All questions answered. Submit and see your score?',
        confirmLabel: 'Submit',
      );
      if (!ok || !mounted) return;
    }
    _trackTime();
    setState(() => _submitting = true);
    _timer?.cancel();
    try {
      final res = await context.read<ApiService>().post('/mock/submit', {
        'test_id': _id,
        'answers': [
          for (var i = 0; i < _qs.length; i++)
            {'index': i, 'choice': _answers[i], 'time_sec': _time[i] ?? 0},
        ],
      });
      (await SharedPreferences.getInstance()).remove(_prefsKey);
      final earned = await ProgressService.instance.mockFinished();
      if (!mounted) return;
      final size = MediaQuery.sizeOf(context);
      if (auto) showTgSnack(context, "Time's up! Your test was submitted.");
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => MockReportScreen(report: Map<String, dynamic>.from(res.data['data'] as Map)),
      ));
      Future.delayed(const Duration(milliseconds: 450), () {
        showConfetti(null);
        celebrate(null, earned, at: Offset(size.width / 2, size.height * 0.3));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  void _palette() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) {
        final c = ctx.tg;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Center(child: TgSheetHandle()),
              Text('${_answers.length} answered · ${_qs.length - _answers.length} left · ${_marked.length} marked',
                  style: tgStyle(14, w: FontWeight.w600, color: c.text)),
              const SizedBox(height: 12),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  itemCount: _qs.length,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 52, mainAxisSpacing: 8, crossAxisSpacing: 8),
                  itemBuilder: (_, i) {
                    final answered = _answers.containsKey(i);
                    final marked = _marked.contains(i);
                    final color = marked ? kProGold : (answered ? kSuccess : c.hint);
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        Navigator.pop(ctx);
                        _go(i);
                      },
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: answered || marked ? color.withValues(alpha: 0.15) : c.bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: i == _index ? kPrimary : color.withValues(alpha: 0.5),
                              width: i == _index ? 2 : 1),
                        ),
                        child: Text('${i + 1}', style: tgStyle(14, w: FontWeight.w700, color: c.text)),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final q = _qs[_index];
    final options = (q['options'] as List).map((e) => '$e').toList();
    final low = _left <= 60;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _submitting) return;
        final leave = await confirmTg(context,
            title: 'Leave the test?',
            message: 'The timer keeps running. Your answers are saved on this phone and you can resume from Mock tests.',
            confirmLabel: 'Leave');
        if (leave && mounted) {
          _trackTime();
          await _persist();
          if (!mounted) return;
          Navigator.of(this.context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Q ${_index + 1}/${_qs.length}'),
          actions: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: (low ? kDanger : kPrimary).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(children: [
                Icon(Icons.timer_outlined, size: 16, color: low ? kDanger : kPrimary),
                const SizedBox(width: 4),
                Text(fmtDuration(_left), style: tgStyle(14, w: FontWeight.w700, color: low ? kDanger : kPrimary)),
              ]),
            ),
            IconButton(icon: const Icon(Icons.grid_view_rounded), tooltip: 'All questions', onPressed: _palette),
            TextButton(onPressed: _submitting ? null : _submit, child: const Text('Submit')),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: LinearProgressIndicator(
              value: _answers.length / _qs.length,
              minHeight: 3,
              backgroundColor: c.divider,
            ),
          ),
        ),
        body: _submitting
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  Row(children: [
                    if ('${q['topic']}'.isNotEmpty)
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: kPrimary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text('${q['topic']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: tgStyle(12, w: FontWeight.w600, color: kPrimary)),
                        ),
                      ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () {
                        setState(() => _marked.contains(_index) ? _marked.remove(_index) : _marked.add(_index));
                        _persist();
                      },
                      icon: Icon(_marked.contains(_index) ? Icons.bookmark : Icons.bookmark_border,
                          size: 18, color: kProGold),
                      label: Text(_marked.contains(_index) ? 'Marked' : 'Mark for review',
                          style: tgStyle(13, color: kProGold)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Text('${q['question']}', style: tgStyle(17, w: FontWeight.w600, color: c.text, height: 1.45)),
                  const SizedBox(height: 18),
                  for (var i = 0; i < options.length; i++)
                    _OptionTile(
                      letter: _letters[i],
                      text: options[i],
                      selected: _answers[_index] == i,
                      onTap: () => _choose(i),
                    ),
                ],
              ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.divider))),
            child: Row(children: [
              OutlinedButton.icon(
                onPressed: _index > 0 ? () => _go(_index - 1) : null,
                icon: const Icon(Icons.chevron_left),
                label: const Text('Prev'),
              ),
              const Spacer(),
              if (_answers.containsKey(_index))
                TextButton(
                  onPressed: () {
                    setState(() => _answers.remove(_index));
                    _persist();
                  },
                  child: const Text('Clear'),
                ),
              const SizedBox(width: 6),
              _index < _qs.length - 1
                  ? FilledButton.icon(
                      onPressed: () => _go(_index + 1),
                      icon: const Icon(Icons.chevron_right),
                      label: const Text('Next'),
                    )
                  : FilledButton.icon(
                      onPressed: _submitting ? null : _submit,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Finish'),
                    ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String letter;
  final String text;
  final bool selected;
  final VoidCallback onTap;
  final Color? overrideColor;
  final IconData? trailing;
  const _OptionTile({
    required this.letter,
    required this.text,
    required this.selected,
    required this.onTap,
    this.overrideColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final color = overrideColor ?? (selected ? kPrimary : null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color != null ? color.withValues(alpha: 0.08) : c.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color ?? c.divider, width: color != null ? 1.6 : 1),
            ),
            child: Row(children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color ?? c.bg,
                  shape: BoxShape.circle,
                ),
                child: Text(letter,
                    style: tgStyle(13.5, w: FontWeight.w700, color: color != null ? Colors.white : c.sub)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: tgStyle(15, color: c.text, height: 1.35))),
              if (trailing != null) ...[const SizedBox(width: 8), Icon(trailing, color: color, size: 20)],
            ]),
          ),
        ),
      ),
    );
  }
}

// ─── Report ─────────────────────────────────────────────────────────────────

class MockReportScreen extends StatefulWidget {
  final Map<String, dynamic>? report;
  final int? testId;
  const MockReportScreen({super.key, this.report, this.testId});

  @override
  State<MockReportScreen> createState() => _MockReportScreenState();
}

class _MockReportScreenState extends State<MockReportScreen> {
  Map<String, dynamic>? _r;
  String? _error;
  String _filter = 'all';
  bool _retaking = false;

  /// Starts a new timed attempt with the same questions, shuffled ([only] "all" or "wrong").
  /// Doesn't use the mock-test allowance.
  Future<void> _retake(String only) async {
    if (_retaking || _r == null) return;
    setState(() => _retaking = true);
    try {
      final res = await context.read<ApiService>().post('/mock/retake', {'id': _r!['id'], 'only': only});
      if (!mounted) return;
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MockTestScreen(test: data)));
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _retaking = false);
    }
  }

  Widget _retakeCard(Map<String, dynamic> r) {
    final c = context.tg;
    final missed = ((r['wrong'] as num?)?.toInt() ?? 0) + ((r['skipped'] as num?)?.toInt() ?? 0);
    return PrepCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.replay_rounded, color: kPrimary, size: 20),
          const SizedBox(width: 8),
          Text('Retest', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
        ]),
        const SizedBox(height: 4),
        Text('Same questions in a new order, with a fresh timer. Retests are free and don\'t use your mock-test limit.',
            style: tgStyle(12.5, color: c.sub)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _retaking ? null : () => _retake('all'),
              icon: _retaking
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.replay_rounded, size: 18),
              label: const Text('Retake test'),
            ),
          ),
          if (missed > 0) ...[
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: _retaking ? null : () => _retake('wrong'),
                child: Text('Only missed ($missed)', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  @override
  void initState() {
    super.initState();
    _r = widget.report;
    if (_r == null) _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<ApiService>().get('/mock/get', params: {'id': widget.testId});
      if (mounted) setState(() => _r = Map<String, dynamic>.from(res.data['data'] as Map));
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  Widget _pdfItem(String title, String sub) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [Text(title), if (!isProUser) ...[const SizedBox(width: 6), const ProBadge(size: 9)]]),
        Text(sub, style: tgStyle(12, color: context.tg.sub)),
      ]);

  /// Pro: the test as a PDF, either with the student's answers or as a blank paper to retake on paper.
  void _pdf(bool mine) {
    final r = _r!;
    final review = (r['review'] as List? ?? []).map((e) => PaperQuestion.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    final topic = '${r['topic'] ?? ''}'.trim();
    openPaperPdf(
      context,
      PaperSpec(
        title: mine ? 'Mock test: answers & solutions' : (topic.isEmpty ? 'Full-syllabus mock test' : 'Mock test: $topic'),
        exam: '${r['exam'] ?? ''}',
        subtitle: topic.isEmpty ? 'Full syllabus' : topic,
        minutes: (((r['duration_sec'] as num?)?.toInt() ?? 600) / 60).ceil(),
        negative: negativeFraction(r['negative_mark'] as num?),
        showMyAnswers: mine,
        omr: !mine,
      ),
      review,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Test report'), actions: [
        if (_r != null)
          PopupMenuButton<bool>(
            tooltip: 'Download PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onSelected: _pdf,
            itemBuilder: (_) => [
              PopupMenuItem(value: true, child: _pdfItem('My answers PDF', 'Score, your answers and solutions')),
              PopupMenuItem(value: false, child: _pdfItem('Question paper PDF', 'Blank paper with OMR sheet and answer key')),
            ],
          ),
      ]),
      body: _r == null
          ? (_error != null
              ? TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load report", message: _error)
              : const Center(child: CircularProgressIndicator()))
          : _body(_r!),
    );
  }

  Widget _body(Map<String, dynamic> r) {
    final c = context.tg;
    final locked = r['report_locked'] == true;
    final review = (r['review'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final topics = (r['topics'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final revise = (r['revise'] as List? ?? []).map((e) => '$e').toList();
    final slowest = (r['slowest'] as List? ?? []).map((e) => (e as num).toInt()).toList();
    final acc = (r['accuracy'] as num?)?.toInt() ?? 0;
    final shown = review.where((q) => switch (_filter) {
          'wrong' => q['choice'] != null && q['is_correct'] != true,
          'skipped' => q['choice'] == null,
          _ => true,
        }).toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(0, 12, 0, 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        PrepCard(
          child: Column(children: [
            Row(children: [
              SizedBox(
                width: 84,
                height: 84,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox(
                    width: 84,
                    height: 84,
                    child: CircularProgressIndicator(
                      value: acc / 100,
                      strokeWidth: 8,
                      backgroundColor: c.bg,
                      valueColor: AlwaysStoppedAnimation(accuracyColor(acc)),
                    ),
                  ),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$acc%', style: tgStyle(20, w: FontWeight.w800, color: c.text)),
                    Text('accuracy', style: tgStyle(10.5, color: c.sub)),
                  ]),
                ]),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Score', style: tgStyle(13, color: c.sub)),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '${r['score']}', style: tgStyle(30, w: FontWeight.w800, color: c.text)),
                    TextSpan(text: ' / ${r['max_score']}', style: tgStyle(16, color: c.sub)),
                  ])),
                  Text(
                    '${(r['topic'] ?? '').toString().isNotEmpty ? r['topic'] : 'Full syllabus'} · '
                    '${(r['negative_mark'] as num?) == 0 ? 'no negative marking' : '−${r['negative_mark']} per wrong'}',
                    style: tgStyle(12, color: c.hint),
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              StatTile('${r['correct']}', 'Correct', color: kSuccess),
              const SizedBox(width: 8),
              StatTile('${r['wrong']}', 'Wrong', color: kDanger),
              const SizedBox(width: 8),
              StatTile('${r['skipped']}', 'Skipped'),
              const SizedBox(width: 8),
              StatTile(fmtMinutes((r['time_taken_sec'] as num?)?.toInt() ?? 0), 'Time'),
            ]),
          ]),
        ),
        _retakeCard(r),
        if (locked)
          const ProUpsellCard(
            title: 'Unlock your full report',
            body: 'See accuracy per topic, time spent on each question and exactly which topics to revise.',
            margin: EdgeInsets.fromLTRB(12, 0, 12, 12),
          )
        else ...[
          if (revise.isNotEmpty)
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.flag_outlined, color: kDanger, size: 20),
                  const SizedBox(width: 8),
                  Text('Revise these next', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                ]),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in revise)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: kDanger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(t, style: tgStyle(13, w: FontWeight.w600, color: kDanger)),
                    ),
                ]),
              ]),
            ),
          if (topics.isNotEmpty)
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Accuracy by topic', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                const SizedBox(height: 12),
                for (final t in topics)
                  AccuracyBar(
                    label: '${t['topic']}',
                    accuracy: (t['accuracy'] as num).toInt(),
                    detail: '${t['correct']}/${t['attempted']} correct · ${t['total']} questions · '
                        '${fmtMinutes(((t['time_sec'] as num?)?.toInt() ?? 0) ~/ ((t['total'] as num).toInt().clamp(1, 999)))} avg',
                  ),
              ]),
            ),
          PrepCard(
            child: Row(children: [
              const Icon(Icons.speed_rounded, color: kPrimary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Average ${fmtMinutes((r['avg_time_sec'] as num?)?.toInt() ?? 0)} per question'
                  '${slowest.isNotEmpty ? ' · slowest: ${slowest.map((i) => 'Q${i + 1}').join(', ')}' : ''}',
                  style: tgStyle(13.5, color: c.text),
                ),
              ),
            ]),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Wrap(spacing: 8, children: [
            for (final f in const [('all', 'All'), ('wrong', 'Wrong'), ('skipped', 'Skipped')])
              ChoiceChip(
                label: Text(f.$2),
                selected: _filter == f.$1,
                onSelected: (_) => setState(() => _filter = f.$1),
              ),
          ]),
        ),
        for (final q in shown) _ReviewCard(q: q),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Nothing here 🎉', textAlign: TextAlign.center, style: tgStyle(14, color: c.sub)),
          ),
      ],
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final Map<String, dynamic> q;
  const _ReviewCard({required this.q});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final options = (q['options'] as List).map((e) => '$e').toList();
    final correct = (q['correct_option'] as num).toInt();
    final choice = (q['choice'] as num?)?.toInt();
    final ok = q['is_correct'] == true;
    final status = choice == null ? ('Skipped', c.hint) : (ok ? ('Correct', kSuccess) : ('Wrong', kDanger));
    return PrepCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Q${(q['index'] as num).toInt() + 1}', style: tgStyle(13, w: FontWeight.w800, color: c.sub)),
          const SizedBox(width: 8),
          Text(status.$1, style: tgStyle(12.5, w: FontWeight.w700, color: status.$2)),
          const Spacer(),
          if (q['time_sec'] != null)
            Text(fmtMinutes((q['time_sec'] as num).toInt()), style: tgStyle(12, color: c.hint)),
        ]),
        const SizedBox(height: 6),
        Text('${q['question']}', style: tgStyle(15, w: FontWeight.w600, color: c.text, height: 1.4)),
        const SizedBox(height: 10),
        for (var i = 0; i < options.length; i++)
          _OptionTile(
            letter: _letters[i],
            text: options[i],
            selected: false,
            onTap: () {},
            overrideColor: i == correct ? kSuccess : (i == choice ? kDanger : null),
            trailing: i == correct ? Icons.check_circle : (i == choice ? Icons.cancel : null),
          ),
        if ('${q['explanation'] ?? ''}'.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
            child: Text('💡 ${q['explanation']}', style: tgStyle(13.5, color: c.text, height: 1.4)),
          ),
      ]),
    );
  }
}
