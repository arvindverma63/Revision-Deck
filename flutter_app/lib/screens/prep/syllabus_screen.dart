import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/chat_widgets.dart' show richMessage;
import '../../widgets/tg_widgets.dart';
import 'prep_widgets.dart';

const _kSylColor = Color(0xFF0EA5E9);

List<Map<String, dynamic>> _maps(dynamic v) =>
    (v as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
List<String> _strs(dynamic v) => (v as List? ?? []).map((e) => '$e').toList();

/// Full syllabus for the student's exam, AI-built once per exam and shared. Every topic opens AI notes that the
/// student can rewrite with AI ("shorter", "in Hindi", "add PYQ-style questions", ...) and tick off when done.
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
    final result = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      builder: (_) => TopicNotesScreen(
        exam: '${_syl['full_name'] ?? _data!['exam']}',
        subject: '${subject['name']}',
        topic: '${topic['name']}',
        topicKey: key,
        points: _strs(topic['points']),
      ),
    ));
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
      body: _data == null
          ? (_error != null
              ? TgEmptyState(
                  icon: Icons.menu_book_outlined,
                  title: 'Couldn\'t load your syllabus',
                  message: _error,
                  actionLabel: 'Try again',
                  onAction: _load,
                )
              : _Building(welcome: widget.welcome))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.only(top: 12, bottom: 32),
                children: [
                  if (widget.welcome)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text('Here\'s everything you need to cover. Open any topic for AI notes you can customise.',
                          style: tgStyle(14, color: c.sub, height: 1.4)),
                    ),
                  _header(c),
                  for (var i = 0; i < _subjects.length; i++) _subjectCard(c, i, _subjects[i]),
                  if (_strs(_syl['tips']).isNotEmpty)
                    PrepCard(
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
                ],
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
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${syl['full_name'] ?? _data!['exam']}',
                  style: tgStyle(19, w: FontWeight.w800, color: Colors.white)),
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
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(
                value: pct,
                strokeWidth: 5,
                backgroundColor: Colors.white24,
                valueColor: const AlwaysStoppedAnimation(Colors.white),
              ),
              Text('${(pct * 100).round()}%', style: tgStyle(13, w: FontWeight.w800, color: Colors.white)),
            ]),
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
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() => open ? _open.remove(i) : _open.add(i)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: _kSylColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Text('${i + 1}', style: tgStyle(16, w: FontWeight.w800, color: _kSylColor)),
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
                    child: LinearProgressIndicator(
                      value: topics.isEmpty ? 0 : done / topics.length,
                      minHeight: 5,
                      backgroundColor: c.bg,
                      valueColor: const AlwaysStoppedAnimation(kSuccess),
                    ),
                  ),
                ]),
              ),
              Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.hint),
            ]),
          ),
        ),
        if (open) ...[
          Divider(height: 1, color: c.divider),
          for (final t in topics) _topicRow(c, s, t),
        ],
      ]),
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
            icon: Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: done ? kSuccess : c.hint),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t['name']}',
                  style: tgStyle(14.5, w: FontWeight.w600, color: done ? c.sub : c.text)
                      .copyWith(decoration: done ? TextDecoration.lineThrough : null)),
              if (points.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(points.join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(12, color: c.sub)),
                ),
            ]),
          ),
          if (_custom.contains(key))
            const _Tag('My notes', kPrimary)
          else if (_ready.contains(key))
            const _Tag('Notes ready', kSuccess),
          Icon(Icons.chevron_right_rounded, color: c.hint),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: tgStyle(10.5, w: FontWeight.w700, color: color)),
      );
}

class _Building extends StatelessWidget {
  final bool welcome;
  const _Building({required this.welcome});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 3.5, color: _kSylColor)),
          const SizedBox(height: 20),
          Text(welcome ? 'Building your syllabus' : 'Loading your syllabus',
              style: tgStyle(17, w: FontWeight.w700, color: c.text)),
          const SizedBox(height: 6),
          Text('AI is mapping every section and topic of your exam. The first time can take up to a minute.',
              textAlign: TextAlign.center, style: tgStyle(13.5, color: c.sub, height: 1.4)),
        ]),
      ),
    );
  }
}

/// AI notes for one topic. The student can rewrite them with AI as often as they like, reset, copy and tick off.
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
  String? _content;
  String? _error;
  String? _instruction;
  bool _custom = false;
  bool _done = false;
  bool _busy = false;

  static const _quick = <(String, String)>[
    ('Shorter', 'Make it shorter: only the must-know points for quick revision'),
    ('More detail', 'Add more depth and detail at exam level'),
    ('Exam questions', 'Add 10 more difficult, exam-level practice questions with answers and explanations'),
    ('Examples', 'Add more examples and solved examples'),
    ('Memory tricks', 'Add mnemonics and memory tricks for every list'),
    ('One-liners', 'Turn it into crisp one-liner points for last-day revision'),
    ('Hindi', 'Rewrite in simple Hindi'),
    ('Hinglish', 'Rewrite in Hinglish'),
    ('English', 'Rewrite in English'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _apply(Map<String, dynamic> d) {
    _content = d['content'] as String?;
    _custom = d['custom'] == true;
    _instruction = d['instruction'] as String?;
    _done = d['done'] == true;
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

  Future<void> _post(String path, Map<String, dynamic> body, String working) async {
    setState(() => _busy = true);
    showTgSnack(context, working);
    try {
      final res = await context.read<ApiService>().post(path, {'topic_key': widget.topicKey, ...body});
      if (!mounted) return;
      setState(() => _apply(Map<String, dynamic>.from(res.data['data'] as Map)));
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _customise() async {
    final instruction = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CustomiseSheet(quick: _quick),
    );
    if (instruction == null || instruction.trim().length < 3 || !mounted) return;
    await _post('/syllabus/customize', {'instruction': instruction.trim()}, 'Rewriting your notes…');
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
            if (_content != null)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'copy') {
                    Clipboard.setData(ClipboardData(text: _content!.replaceAll('**', '').replaceAll('## ', '')));
                    showTgSnack(context, 'Notes copied');
                  } else if (v == 'reset') {
                    _post('/syllabus/reset', {}, 'Restoring the original notes…');
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'copy', child: Text('Copy notes')),
                  if (_custom) const PopupMenuItem(value: 'reset', child: Text('Reset to original notes')),
                ],
              ),
          ],
        ),
        body: _content == null
            ? (_error != null
                ? TgEmptyState(
                    icon: Icons.description_outlined,
                    title: 'Couldn\'t load the notes',
                    message: _error,
                    actionLabel: 'Try again',
                    onAction: _load,
                  )
                : _notesLoading(c))
            : Stack(children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(0, 12, 0, 110),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        _Tag(widget.subject, _kSylColor),
                        if (_custom) const _Tag('Customised by you', kPrimary),
                        if (_done) const _Tag('Done', kSuccess),
                      ]),
                    ),
                    if (_custom && (_instruction ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Text('“$_instruction”', style: tgStyle(12.5, color: c.sub).copyWith(fontStyle: FontStyle.italic)),
                      ),
                    PrepCard(child: _NotesBody(_content!)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                      child: Text('AI-generated notes. Check key facts with your textbook or the official syllabus.',
                          style: tgStyle(11.5, color: c.hint)),
                    ),
                  ],
                ),
                if (_busy) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 3)),
              ]),
        bottomNavigationBar: _content == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _customise,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('Customise with AI'),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _toggleDone,
                      icon: Icon(_done ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
                          size: 18, color: _done ? kSuccess : null),
                      label: Text(_done ? 'Done' : 'Mark done'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                    ),
                  ]),
                ),
              ),
      ),
    );
  }

  Widget _notesLoading(TgColors c) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 40, height: 40, child: CircularProgressIndicator(strokeWidth: 3.5)),
            const SizedBox(height: 18),
            Text('Writing your notes', style: tgStyle(16.5, w: FontWeight.w700, color: c.text)),
            const SizedBox(height: 6),
            Text('AI is writing and fact-checking exam-level notes on ${widget.topic}. This takes up to a minute the first time.',
                textAlign: TextAlign.center, style: tgStyle(13.5, color: c.sub, height: 1.4)),
          ]),
        ),
      );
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
            Container(width: 4, height: 18, decoration: BoxDecoration(color: _kSylColor, borderRadius: BorderRadius.circular(2))),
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
                    child: Container(width: 5, height: 5, decoration: const BoxDecoration(color: _kSylColor, shape: BoxShape.circle)),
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

class _CustomiseSheet extends StatefulWidget {
  final List<(String, String)> quick;
  const _CustomiseSheet({required this.quick});

  @override
  State<_CustomiseSheet> createState() => _CustomiseSheetState();
}

class _CustomiseSheetState extends State<_CustomiseSheet> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Center(child: TgSheetHandle()),
            const SizedBox(height: 8),
            Text('Customise with AI', style: tgStyle(18, w: FontWeight.w800, color: c.text)),
            const SizedBox(height: 4),
            Text('Pick a change or describe your own. You can do this as many times as you like.',
                style: tgStyle(13, color: c.sub)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (label, instruction) in widget.quick)
                ActionChip(
                  label: Text(label),
                  onPressed: () => Navigator.pop(context, instruction),
                ),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              minLines: 2,
              maxLines: 4,
              maxLength: 300,
              textInputAction: TextInputAction.newline,
              decoration: const InputDecoration(
                hintText: 'e.g. Add a table of important dates as points, or focus on questions asked in UP Police',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(context, _ctrl.text),
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text('Rewrite notes'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
