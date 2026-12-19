import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/animations.dart';
import '../../widgets/chat_widgets.dart' show richMessage, normalizeAiText;
import '../../widgets/tg_widgets.dart';
import 'prep_widgets.dart';
import 'topic_test_screen.dart';

const kSylColor = Color(0xFF0EA5E9);

List<Map<String, dynamic>> _maps(dynamic v) =>
    (v as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
List<String> _strs(dynamic v) => (v as List? ?? []).map((e) => '$e').toList();

/// Smooth fade + slight rise, used for every syllabus screen.
Route<T> syllabusRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) {
        final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );

/// Full syllabus for the student's exam, AI-built once per exam and shared. Every topic opens AI notes the student
/// can ask about, add to, rewrite, and test themselves on.
class SyllabusScreen extends StatefulWidget {
  /// Shown straight after onboarding, with a short welcome line.
  final bool welcome;
  const SyllabusScreen({super.key, this.welcome = false});

  @override
  State<SyllabusScreen> createState() => _SyllabusScreenState();
}

class _SyllabusScreenState extends State<SyllabusScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  final Map<String, bool> _done = {};
  final Set<String> _custom = {};
  final Set<String> _ready = {};
  final Set<int> _open = {0};

  Map<String, dynamic> get _syl => Map<String, dynamic>.from(_data!['syllabus'] as Map);
  List<Map<String, dynamic>> get _subjects => _maps(_syl['subjects']);
  int get _total => _subjects.fold(0, (n, s) => n + (s['topics'] as List).length);
  int get _doneCount => _done.values.where((v) => v).length;
  String get _examName => '${_syl['full_name'] ?? _data!['exam']}';

  @override
  void initState() {
    super.initState();
    explorePrepTool('syllabus');
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await context.read<ApiService>().get('/syllabus/get');
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      if (!mounted) return;
      setState(() {
        _data = d;
        _done.clear();
        _custom.clear();
        (d['progress'] as Map? ?? {}).forEach((k, v) {
          final m = Map<String, dynamic>.from(v as Map);
          _done['$k'] = m['done'] == true;
          if (m['custom'] == true) _custom.add('$k');
        });
        _ready
          ..clear()
          ..addAll(_strs(d['ready']));
      });
      _prefetch();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  /// Quietly prepares notes for the next two topics that aren't ready yet, so they open instantly.
  Future<void> _prefetch() async {
    final api = context.read<ApiService>();
    final keys = [
      for (final s in _subjects)
        for (final t in _maps(s['topics']))
          if (!_ready.contains(t['key']) && _done[t['key']] != true) '${t['key']}'
    ].take(2);
    for (final k in keys) {
      try {
        await api.get('/syllabus/notes', params: {'topic_key': k});
        if (mounted) setState(() => _ready.add(k));
      } catch (_) {
        return; // Out of AI for today or offline: notes will build when opened.
      }
    }
  }

  Future<void> _toggle(String key, bool done) async {
    HapticFeedback.selectionClick();
    setState(() => _done[key] = done);
    try {
      await context.read<ApiService>().post('/syllabus/progress', {'topic_key': key, 'done': done});
    } catch (e) {
      if (!mounted) return;
      setState(() => _done[key] = !done);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _openTopic(Map<String, dynamic> subject, Map<String, dynamic> topic) async {
    final key = '${topic['key']}';
    final result = await Navigator.of(context).push<Map<String, dynamic>>(syllabusRoute(TopicNotesScreen(
      exam: _examName,
      subject: '${subject['name']}',
      topic: '${topic['name']}',
      topicKey: key,
      points: _strs(topic['points']),
    )));
    if (!mounted || result == null) return;
    setState(() {
      _ready.add(key);
      _done[key] = result['done'] == true;
      result['custom'] == true ? _custom.add(key) : _custom.remove(key);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: const Text('My syllabus')),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        switchInCurve: Curves.easeOutCubic,
        child: _data == null
            ? (_error != null
                ? TgEmptyState(
                    key: const ValueKey('err'),
                    icon: Icons.menu_book_outlined,
                    title: 'Couldn\'t load your syllabus',
                    message: _error,
                    actionLabel: 'Try again',
                    onAction: _load,
                  )
                : _Building(key: const ValueKey('load'), welcome: widget.welcome))
            : RefreshIndicator(
                key: const ValueKey('list'),
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.only(top: 12, bottom: 32),
                  children: [
                    if (widget.welcome)
                      FadeSlideIn(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Text(
                              'Here\'s everything you need to cover. Open any topic for AI notes you can ask about, add to, change or test yourself on.',
                              style: tgStyle(14, color: c.sub, height: 1.4)),
                        ),
                      ),
                    FadeSlideIn(child: _header(c)),
                    for (var i = 0; i < _subjects.length; i++)
                      FadeSlideIn(
                        delay: Duration(milliseconds: 60 + 45 * i.clamp(0, 8)),
                        child: _subjectCard(c, i, _subjects[i]),
                      ),
                    if (_strs(_syl['tips']).isNotEmpty)
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 420),
                        child: PrepCard(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              const Icon(Icons.tips_and_updates_outlined, color: kWarning, size: 20),
                              const SizedBox(width: 8),
                              Text('Preparation tips', style: tgStyle(15, w: FontWeight.w700, color: c.text)),
                            ]),
                            const SizedBox(height: 8),
                            for (final tip in _strs(_syl['tips']))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text('• $tip', style: tgStyle(13.5, color: c.text, height: 1.4)),
                              ),
                          ]),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _header(TgColors c) {
    final syl = _syl;
    final pct = _total == 0 ? 0.0 : _doneCount / _total;
    final verified = syl['verified'] == true;
    final pattern = _strs(syl['pattern']);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF2563EB)]),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_examName, style: tgStyle(19, w: FontWeight.w800, color: Colors.white)),
              if ('${syl['conducted_by'] ?? ''}'.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('${syl['conducted_by']}', style: tgStyle(12.5, color: Colors.white70)),
                ),
            ]),
          ),
          SizedBox(
            width: 58,
            height: 58,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: pct),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Stack(alignment: Alignment.center, children: [
                CircularProgressIndicator(
                  value: v,
                  strokeWidth: 5,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
                Text('${(v * 100).round()}%', style: tgStyle(13, w: FontWeight.w800, color: Colors.white)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Text('$_doneCount of $_total topics done · ${_subjects.length} sections',
            style: tgStyle(13, w: FontWeight.w600, color: Colors.white)),
        if (pattern.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('EXAM PATTERN', style: tgStyle(10.5, w: FontWeight.w800, color: Colors.white70, letterSpacing: 0.6)),
              const SizedBox(height: 4),
              for (final p in pattern)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text('• $p', style: tgStyle(12.5, color: Colors.white, height: 1.35)),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Icon(verified ? Icons.verified_outlined : Icons.info_outline, size: 14, color: Colors.white70),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              verified
                  ? 'Pattern checked against the official notification'
                  : 'AI-generated. Check the latest official notification.',
              style: tgStyle(11.5, color: Colors.white70),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _subjectCard(TgColors c, int i, Map<String, dynamic> s) {
    final topics = _maps(s['topics']);
    final done = topics.where((t) => _done[t['key']] == true).length;
    final open = _open.contains(i);
    return PrepCard(
      padding: EdgeInsets.zero,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => open ? _open.remove(i) : _open.add(i));
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
              child: Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: kSylColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                  alignment: Alignment.center,
                  child: done == topics.length && topics.isNotEmpty
                      ? const Icon(Icons.check_rounded, color: kSuccess)
                      : Text('${i + 1}', style: tgStyle(16, w: FontWeight.w800, color: kSylColor)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${s['name']}', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                    const SizedBox(height: 2),
                    Text(
                      [if ('${s['weight'] ?? ''}'.isNotEmpty) '${s['weight']}', '$done/${topics.length} topics'].join(' · '),
                      style: tgStyle(12.5, color: c.sub),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: topics.isEmpty ? 0 : done / topics.length),
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => LinearProgressIndicator(
                          value: v,
                          minHeight: 5,
                          backgroundColor: c.bg,
                          valueColor: const AlwaysStoppedAnimation(kSuccess),
                        ),
                      ),
                    ),
                  ]),
                ),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: Icon(Icons.expand_more_rounded, color: c.hint),
                ),
              ]),
            ),
          ),
          if (open) ...[
            Divider(height: 1, color: c.divider),
            for (final t in topics) _topicRow(c, s, t),
          ],
        ]),
      ),
    );
  }

  Widget _topicRow(TgColors c, Map<String, dynamic> s, Map<String, dynamic> t) {
    final key = '${t['key']}';
    final done = _done[key] == true;
    final points = _strs(t['points']);
    return InkWell(
      onTap: () => _openTopic(s, t),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
        child: Row(children: [
          IconButton(
            tooltip: done ? 'Mark not done' : 'Mark done',
            onPressed: () => _toggle(key, !done),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
              child: Icon(
                done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                key: ValueKey(done),
                color: done ? kSuccess : c.hint,
              ),
            ),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: tgStyle(14.5, w: FontWeight.w600, color: done ? c.sub : c.text)
                    .copyWith(decoration: done ? TextDecoration.lineThrough : null),
                child: Text('${t['name']}'),
              ),
              if (points.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(points.join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(12, color: c.sub)),
                ),
            ]),
          ),
          if (_custom.contains(key))
            const SylTag('My notes', kPrimary)
          else if (_ready.contains(key))
            const SylTag('Notes ready', kSuccess),
          Icon(Icons.chevron_right_rounded, color: c.hint),
        ]),
      ),
    );
  }
}

class SylTag extends StatelessWidget {
  final String text;
  final Color color;
  const SylTag(this.text, this.color, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: tgStyle(10.5, w: FontWeight.w700, color: color)),
      );
}

/// Gently pulsing placeholder block.
class SylShimmer extends StatefulWidget {
  final double height;
  final double? width;
  final double radius;
  const SylShimmer({super.key, required this.height, this.width, this.radius = 10});

  @override
  State<SylShimmer> createState() => _SylShimmerState();
}

class _SylShimmerState extends State<SylShimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
        child: Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(color: context.tg.divider, borderRadius: BorderRadius.circular(widget.radius)),
        ),
      );
}

class _Building extends StatelessWidget {
  final bool welcome;
  const _Building({super.key, required this.welcome});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF2563EB)]),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(children: [
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(welcome ? 'Building your syllabus' : 'Loading your syllabus',
                    style: tgStyle(16, w: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 3),
                Text('Mapping every section and topic of your exam. The first time can take up to a minute.',
                    style: tgStyle(12.5, color: Colors.white70, height: 1.35)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < 4; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.divider),
            ),
            child: const Row(children: [
              SylShimmer(height: 40, width: 40, radius: 12),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SylShimmer(height: 14, width: 170),
                  SizedBox(height: 8),
                  SylShimmer(height: 10, width: 110),
                  SizedBox(height: 10),
                  SylShimmer(height: 5),
                ]),
              ),
            ]),
          ),
      ],
    );
  }
}

/// One suggestion in the topic's AI box. [intent]: answer | add | rewrite | test.
class _Suggestion {
  final String label;
  final IconData icon;
  final String message;
  final String intent;
  const _Suggestion(this.label, this.icon, this.message, this.intent);
}

const _kSuggestions = <_Suggestion>[
  _Suggestion('Take a test', Icons.quiz_outlined, '', 'test'),
  _Suggestion('Add examples', Icons.add_circle_outline, 'Add more solved examples', 'add'),
  _Suggestion('Easier language', Icons.auto_fix_high, 'Rewrite in easy, simple language so a beginner understands', 'rewrite'),
  _Suggestion('Hard questions', Icons.local_fire_department_outlined,
      'Give me 10 important and difficult exam-level questions on this topic with answers', 'answer'),
  _Suggestion('Add exam Qs', Icons.history_edu_outlined, 'Add 10 exam-style practice questions with answers and explanations', 'add'),
  _Suggestion('Shorter', Icons.short_text, 'Make it shorter: only the must-know points', 'rewrite'),
  _Suggestion('Memory tricks', Icons.psychology_outlined, 'Add mnemonics and memory tricks', 'add'),
  _Suggestion('Explain simply', Icons.lightbulb_outline, 'Explain this topic to me simply, step by step, with an example', 'answer'),
  _Suggestion('हिंदी', Icons.translate, 'Rewrite in simple Hindi', 'rewrite'),
  _Suggestion('Hinglish', Icons.translate, 'Rewrite in Hinglish', 'rewrite'),
];

/// AI notes for one topic, with an "ask, add or change anything" box: the AI answers questions, adds new sections,
/// rewrites the notes, or sets a test, and every change can be undone.
class TopicNotesScreen extends StatefulWidget {
  final String exam;
  final String subject;
  final String topic;
  final String topicKey;
  final List<String> points;
  const TopicNotesScreen({
    super.key,
    required this.exam,
    required this.subject,
    required this.topic,
    required this.topicKey,
    this.points = const [],
  });

  @override
  State<TopicNotesScreen> createState() => _TopicNotesScreenState();
}

class _TopicNotesScreenState extends State<TopicNotesScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final List<Map<String, String>> _chat = [];
  String? _content;
  String? _error;
  String? _instruction;
  String? _working;
  bool _custom = false;
  bool _done = false;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> d) {
    _content = d['content'] as String?;
    _custom = d['custom'] == true;
    _instruction = d['instruction'] as String?;
    _done = d['done'] == true;
    _version++;
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await context.read<ApiService>().get('/syllabus/notes', params: {'topic_key': widget.topicKey});
      if (mounted) setState(() => _apply(Map<String, dynamic>.from(res.data['data'] as Map)));
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  /// Runs a request that changes the notes, then offers Undo (back to the version before it).
  Future<void> _change(String path, Map<String, dynamic> body, String working, String doneText) async {
    final before = _content;
    final wasCustom = _custom;
    final d = await _post(path, body, working);
    if (d == null || !mounted || !d.containsKey('content')) return;
    final added = d['intent'] == 'add' || path == '/syllabus/append';
    if (added) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic);
        }
      });
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(doneText),
        duration: const Duration(seconds: 6),
        action: before == null
            ? null
            : SnackBarAction(
                label: 'Undo',
                onPressed: () => wasCustom
                    ? _post('/syllabus/save', {'content': before, 'instruction': 'Undo'}, 'Undoing…')
                    : _post('/syllabus/reset', {}, 'Undoing…'),
              ),
      ));
  }

  Future<Map<String, dynamic>?> _post(String path, Map<String, dynamic> body, String working) async {
    setState(() => _working = working);
    try {
      final res = await context.read<ApiService>().post(path, {'topic_key': widget.topicKey, ...body});
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      if (mounted && d.containsKey('content')) setState(() => _apply(d));
      return d;
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
      return null;
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  /// Sends anything the student typed (or a suggestion) to the AI.
  Future<void> _send(String message, {String intent = 'auto'}) async {
    if (_working != null) return;
    if (intent == 'test') return _startTest(focus: message);
    final text = message.trim();
    if (text.length < 2) return;
    _focus.unfocus();
    _input.clear();
    if (intent == 'add' || intent == 'rewrite') {
      return _change('/syllabus/ask', {'message': text, 'intent': intent},
          intent == 'add' ? 'Adding to your notes…' : 'Rewriting your notes…',
          intent == 'add' ? 'Added to your notes' : 'Notes updated');
    }
    // Free text: the server decides whether it's a question, an addition, a rewrite or a test.
    final before = _content;
    final wasCustom = _custom;
    final d = await _post('/syllabus/ask', {
      'message': text,
      'intent': intent,
      'history': _chat.length > 6 ? _chat.sublist(_chat.length - 6) : _chat,
    }, 'Working on it…');
    if (d == null || !mounted) {
      if (d == null) _input.text = text;
      return;
    }
    switch (d['intent']) {
      case 'test':
        await _startTest(focus: text);
      case 'answer':
        final reply = '${d['reply'] ?? ''}';
        _chat
          ..add({'role': 'user', 'content': text})
          ..add({'role': 'assistant', 'content': reply});
        await _showAnswer(text, reply);
      default:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(d['intent'] == 'add' ? 'Added to your notes' : 'Notes updated'),
            duration: const Duration(seconds: 6),
            action: before == null
                ? null
                : SnackBarAction(
                    label: 'Undo',
                    onPressed: () => wasCustom
                        ? _post('/syllabus/save', {'content': before, 'instruction': 'Undo'}, 'Undoing…')
                        : _post('/syllabus/reset', {}, 'Undoing…'),
                  ),
          ));
    }
  }

  Future<void> _showAnswer(String question, String reply) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AnswerSheet(question: question, reply: reply),
    );
    if (!mounted || action == null) return;
    if (action == 'add') {
      final heading = question.length > 60 ? '${question.substring(0, 57)}…' : question;
      await _change('/syllabus/append', {'text': normalizeAiText(reply), 'heading': heading},
          'Adding to your notes…', 'Added to your notes');
    } else if (action == 'followup') {
      _focus.requestFocus();
    }
  }

  Future<void> _startTest({String focus = ''}) async {
    _focus.unfocus();
    final setup = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TestSetupSheet(topic: widget.topic),
    );
    if (setup == null || !mounted) return;
    final mistakes = await Navigator.of(context).push<String>(syllabusRoute(TopicTestScreen(
      topic: widget.topic,
      topicKey: widget.topicKey,
      count: setup['count'] as int,
      difficulty: setup['difficulty'] as String,
      focus: focus,
    )));
    if (mistakes != null && mistakes.length > 20 && mounted) {
      await _change('/syllabus/append', {'text': mistakes, 'heading': 'Mistakes from my test'},
          'Adding to your notes…', 'Your mistakes were added to the notes');
    }
  }

  Future<void> _toggleDone() async {
    final next = !_done;
    setState(() => _done = next);
    HapticFeedback.lightImpact();
    try {
      await context.read<ApiService>().post('/syllabus/progress', {'topic_key': widget.topicKey, 'done': next});
      if (mounted && next) showTgSnack(context, 'Topic marked as done');
    } catch (e) {
      if (!mounted) return;
      setState(() => _done = !next);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop({'done': _done, 'custom': _custom});
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          title: Text(widget.topic, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            if (_content != null) ...[
              IconButton(
                tooltip: _done ? 'Mark not done' : 'Mark done',
                onPressed: _toggleDone,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                  child: Icon(_done ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
                      key: ValueKey(_done), color: _done ? kSuccess : null),
                ),
              ),
              IconButton(tooltip: 'Take a test', onPressed: () => _startTest(), icon: const Icon(Icons.quiz_outlined)),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'copy') {
                    Clipboard.setData(ClipboardData(text: _content!.replaceAll('**', '').replaceAll('## ', '')));
                    showTgSnack(context, 'Notes copied');
                  } else if (v == 'reset') {
                    _change('/syllabus/reset', {}, 'Restoring the original notes…', 'Original notes restored');
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'copy', child: Text('Copy notes')),
                  if (_custom) const PopupMenuItem(value: 'reset', child: Text('Reset to original notes')),
                ],
              ),
            ],
          ],
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: _content == null
              ? (_error != null
                  ? TgEmptyState(
                      key: const ValueKey('err'),
                      icon: Icons.description_outlined,
                      title: 'Couldn\'t load the notes',
                      message: _error,
                      actionLabel: 'Try again',
                      onAction: _load,
                    )
                  : _NotesSkeleton(key: const ValueKey('load'), topic: widget.topic))
              : Column(key: const ValueKey('notes'), children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    child: _working == null ? const SizedBox(width: double.infinity) : _WorkingBar(_working!),
                  ),
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            SylTag(widget.subject, kSylColor),
                            if (_custom) const SylTag('Customised by you', kPrimary),
                            if (_done) const SylTag('Done', kSuccess),
                          ]),
                        ),
                        if (_custom && (_instruction ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: Text('Last change: “$_instruction”',
                                style: tgStyle(12.5, color: c.sub).copyWith(fontStyle: FontStyle.italic)),
                          ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 400),
                          child: PrepCard(key: ValueKey(_version), child: _NotesBody(_content!)),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Text('AI-generated notes. Check key facts with your textbook or the official syllabus.',
                              style: tgStyle(11.5, color: c.hint)),
                        ),
                      ],
                    ),
                  ),
                  _composer(c),
                ]),
        ),
      ),
    );
  }

  Widget _composer(TgColors c) => Container(
        decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.divider))),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                itemCount: _kSuggestions.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = _kSuggestions[i];
                  final test = s.intent == 'test';
                  return Material(
                    color: test ? kSylColor.withValues(alpha: 0.14) : c.bg,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: _working != null ? null : () => _send(s.message, intent: s.intent),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(children: [
                          Icon(s.icon, size: 16, color: test ? kSylColor : c.sub),
                          const SizedBox(width: 5),
                          Text(s.label, style: tgStyle(13, w: FontWeight.w600, color: test ? kSylColor : c.text)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 600,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (v) => _send(v),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'Ask, add or change anything…',
                      filled: true,
                      fillColor: c.bg,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ListenableBuilder(
                  listenable: _input,
                  builder: (_, __) {
                    final can = _input.text.trim().length > 1 && _working == null;
                    return AnimatedScale(
                      scale: can ? 1 : 0.85,
                      duration: const Duration(milliseconds: 180),
                      child: IconButton.filled(
                        onPressed: can ? () => _send(_input.text) : null,
                        icon: const Icon(Icons.auto_awesome, size: 20),
                      ),
                    );
                  },
                ),
              ]),
            ),
          ]),
        ),
      );
}

class _WorkingBar extends StatelessWidget {
  final String text;
  const _WorkingBar(this.text);

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: kSylColor.withValues(alpha: 0.1),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.2, color: kSylColor)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: tgStyle(13, w: FontWeight.w600, color: kSylColor))),
        ]),
      );
}

class _NotesSkeleton extends StatelessWidget {
  final String topic;
  const _NotesSkeleton({super.key, required this.topic});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        Row(children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Writing and fact-checking notes on $topic. The first time takes up to a minute.',
                style: tgStyle(13, color: c.sub, height: 1.35)),
          ),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.divider)),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SylShimmer(height: 16, width: 140),
            SizedBox(height: 12),
            SylShimmer(height: 11),
            SizedBox(height: 7),
            SylShimmer(height: 11),
            SizedBox(height: 7),
            SylShimmer(height: 11, width: 220),
            SizedBox(height: 20),
            SylShimmer(height: 16, width: 120),
            SizedBox(height: 12),
            SylShimmer(height: 11),
            SizedBox(height: 7),
            SylShimmer(height: 11, width: 260),
            SizedBox(height: 7),
            SylShimmer(height: 11),
          ]),
        ),
      ],
    );
  }
}

/// Renders notes: "## Section" lines as headings, "• " bullets, numbered lines and **bold**.
class _NotesBody extends StatelessWidget {
  final String text;
  const _NotesBody(this.text);

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final body = tgStyle(14.5, color: c.text, height: 1.5);
    final blocks = <Widget>[];
    for (final raw in text.replaceAll('\r\n', '\n').split('\n')) {
      final line = raw.trimRight();
      final t = line.trim();
      if (t.isEmpty) {
        blocks.add(const SizedBox(height: 6));
      } else if (RegExp(r'^#{1,4}\s').hasMatch(t)) {
        blocks.add(Padding(
          padding: EdgeInsets.only(top: blocks.isEmpty ? 0 : 14, bottom: 6),
          child: Row(children: [
            Container(width: 4, height: 18, decoration: BoxDecoration(color: kSylColor, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 8),
            Expanded(
              child: Text(t.replaceFirst(RegExp(r'^#+\s*'), '').replaceAll('**', ''),
                  style: tgStyle(16, w: FontWeight.w800, color: c.text)),
            ),
          ]),
        ));
      } else {
        final indent = (line.length - line.trimLeft().length).clamp(0, 6) * 3.0;
        final bullet = RegExp(r'^[-*•]\s+').hasMatch(t);
        final content = bullet ? t.replaceFirst(RegExp(r'^[-*•]\s+'), '') : t;
        blocks.add(Padding(
          padding: EdgeInsets.only(left: indent, bottom: 3),
          child: bullet
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 8),
                    child: Container(width: 5, height: 5, decoration: const BoxDecoration(color: kSylColor, shape: BoxShape.circle)),
                  ),
                  Expanded(child: SelectableText.rich(richMessage(content, body))),
                ])
              : SelectableText.rich(richMessage(content, body)),
        ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocks);
  }
}

/// AI answer to a question about the topic, with "Add to my notes", "Copy" and "Ask a follow-up".
class _AnswerSheet extends StatelessWidget {
  final String question;
  final String reply;
  const _AnswerSheet({required this.question, required this.reply});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scroll) => Container(
        decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
        child: Column(children: [
          const Padding(padding: EdgeInsets.only(top: 8), child: TgSheetHandle()),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: kPrimary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                    child: Text(question, style: tgStyle(14, w: FontWeight.w600, color: c.text)),
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  const Icon(Icons.auto_awesome, size: 18, color: kSylColor),
                  const SizedBox(width: 6),
                  Text('AI Tutor', style: tgStyle(13, w: FontWeight.w700, color: kSylColor)),
                ]),
                const SizedBox(height: 8),
                FadeSlideIn(
                  child: SelectableText.rich(richMessage(reply, tgStyle(14.5, color: c.text, height: 1.55))),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context, 'add'),
                    icon: const Icon(Icons.note_add_outlined, size: 18),
                    label: const Text('Add to my notes'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Copy',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: normalizeAiText(reply).replaceAll('**', '')));
                    showTgSnack(context, 'Copied');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 20),
                ),
                IconButton.outlined(
                  tooltip: 'Ask a follow-up',
                  onPressed: () => Navigator.pop(context, 'followup'),
                  icon: const Icon(Icons.reply_rounded, size: 20),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
