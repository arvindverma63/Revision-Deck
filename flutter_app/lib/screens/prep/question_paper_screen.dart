import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../services/paper_pdf.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'prep_widgets.dart';

const kPaperColor = Color(0xFF4F46E5);

/// Pro: AI practice question papers. Lists saved papers and opens the designer.
class QuestionPaperScreen extends StatefulWidget {
  const QuestionPaperScreen({super.key});

  @override
  State<QuestionPaperScreen> createState() => _QuestionPaperScreenState();
}

class _QuestionPaperScreenState extends State<QuestionPaperScreen> {
  List<Map<String, dynamic>>? _papers;
  int _leftToday = 0;
  String? _error;
  bool _needsPro = false;
  int? _opening;

  @override
  void initState() {
    super.initState();
    explorePrepTool('papers');
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await context.read<ApiService>().get('/papers/list');
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      if (!mounted) return;
      setState(() {
        _needsPro = false;
        _papers = (d['papers'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _leftToday = (d['left_today'] as num?)?.toInt() ?? 0;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isProRequiredError(e) ? _needsPro = true : _error = apiErrorMessage(e));
    }
  }

  Future<void> _design() async {
    final made = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PaperDesignerScreen(leftToday: _leftToday)),
    );
    if (made == true) _load();
  }

  Future<void> _open(Map<String, dynamic> p) async {
    final id = (p['id'] as num).toInt();
    setState(() => _opening = id);
    try {
      final res = await context.read<ApiService>().get('/papers/get', params: {'id': id});
      if (!mounted) return;
      await openSavedPaper(context, Map<String, dynamic>.from(res.data['data'] as Map));
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    if (!await confirmTg(context,
        title: 'Delete this paper?', message: '"${p['title']}" will be removed.', confirmLabel: 'Delete', danger: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _papers?.remove(p));
    try {
      await context.read<ApiService>().post('/papers/delete', {'id': p['id']});
    } catch (e) {
      if (mounted) {
        showTgSnack(context, apiErrorMessage(e));
        _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      appBar: AppBar(title: const Text('Question papers')),
      floatingActionButton: _papers == null || _needsPro
          ? null
          : FloatingActionButton.extended(
              onPressed: _design,
              backgroundColor: kPaperColor,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Design a paper'),
            ),
      body: _needsPro
          ? TgEmptyState(
              icon: Icons.description_outlined,
              color: kPaperColor,
              title: 'Practice question papers',
              message: 'Design a real exam-style paper with AI: pick topics, questions, difficulty and marking. '
                  'Download a print-ready PDF with instructions, sections, an OMR sheet and an answer key with solutions.',
              actionLabel: 'See Pro plans',
              onAction: () async {
                if (await showProSheet(context) && mounted) _load();
              },
            )
          : _papers == null
              ? (_error != null
                  ? TgEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: "Couldn't load papers",
                      message: _error,
                      actionLabel: 'Try again',
                      onAction: _load)
                  : const Center(child: CircularProgressIndicator()))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(0, 12, 0, 96 + MediaQuery.paddingOf(context).bottom),
                    children: [
                      PrepCard(
                        onTap: _design,
                        child: Row(children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [Color(0xFF818CF8), kPaperColor]),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: const Icon(Icons.description_outlined, color: Colors.white, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Design a new paper', style: tgStyle(16, w: FontWeight.w700, color: c.text)),
                              const SizedBox(height: 2),
                              Text('Exam-style PDF with OMR sheet and answer key · $_leftToday left today',
                                  style: tgStyle(12.5, color: c.sub, height: 1.3)),
                            ]),
                          ),
                          Icon(Icons.chevron_right, color: c.sub),
                        ]),
                      ),
                      if (_papers!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                          child: Text('YOUR PAPERS', style: tgStyle(12.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.fromLTRB(28, 28, 28, 0),
                          child: Text('Papers you make are saved here, so you can download them again any time.',
                              textAlign: TextAlign.center, style: tgStyle(13.5, color: c.sub, height: 1.4)),
                        ),
                      for (final p in _papers!) _paperTile(p),
                    ],
                  ),
                ),
    );
  }

  Widget _paperTile(Map<String, dynamic> p) {
    final c = context.tg;
    final spec = Map<String, dynamic>.from(p['spec'] as Map? ?? {});
    final created = DateTime.tryParse('${p['created_at']}')?.toLocal();
    final opening = _opening == (p['id'] as num).toInt();
    final bits = [
      '${p['question_count']} Qs',
      if (spec['minutes'] != null) '${spec['minutes']} min',
      _cap('${spec['difficulty'] ?? ''}'),
      if (created != null) '${created.day}/${created.month}/${created.year}',
    ].where((s) => s.isNotEmpty);
    return PrepCard(
      onTap: opening ? null : () => _open(p),
      child: Row(children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: kPaperColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: opening
              ? const Padding(padding: EdgeInsets.all(11), child: CircularProgressIndicator(strokeWidth: 2.2))
              : const Icon(Icons.picture_as_pdf_outlined, color: kPaperColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['title']}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(15, w: FontWeight.w700, color: c.text)),
            const SizedBox(height: 2),
            Text('${p['exam']} · ${bits.join(' · ')}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(12.5, color: c.sub)),
          ]),
        ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert, color: c.sub),
          onSelected: (v) => v == 'delete' ? _delete(p) : _open(p),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'open', child: Text('Download PDF')),
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ]),
    );
  }
}

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Opens a paper returned by /papers/get or /papers/generate as a PDF.
Future<void> openSavedPaper(BuildContext context, Map<String, dynamic> d) {
  final spec = Map<String, dynamic>.from(d['spec'] as Map? ?? {});
  final topics = (spec['topics'] as List? ?? []).map((e) => '$e').toList();
  final diff = '${spec['difficulty'] ?? 'mixed'}';
  return openPaperPdf(
    context,
    PaperSpec(
      title: '${d['title']}',
      exam: '${d['exam']}',
      subtitle: [
        topics.isEmpty ? 'Full syllabus' : topics.join(', '),
        diff == 'mixed' ? 'Mixed difficulty' : '${_cap(diff)} level',
      ].join(' · '),
      minutes: (spec['minutes'] as num?)?.toInt() ?? 30,
      marks: (spec['marks'] as num?)?.toDouble() ?? 1,
      negative: negativeFraction(spec['negative'] as num?),
      sections: spec['sections'] != false,
      answerKey: spec['answer_key'] != false,
      explanations: spec['explanations'] != false,
      omr: spec['omr'] == true,
      date: DateTime.tryParse('${d['created_at']}')?.toLocal(),
    ),
    (d['questions'] as List? ?? []).map((e) => PaperQuestion.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
  );
}

/// The paper designer: everything the student can choose before AI writes the paper.
class PaperDesignerScreen extends StatefulWidget {
  final int leftToday;
  const PaperDesignerScreen({super.key, required this.leftToday});

  @override
  State<PaperDesignerScreen> createState() => _PaperDesignerScreenState();
}

class _PaperDesignerScreenState extends State<PaperDesignerScreen> {
  final _title = TextEditingController();
  final _exam = TextEditingController();
  final _topicCtrl = TextEditingController();
  final List<String> _topics = [];
  int _count = 25;
  String _difficulty = 'mixed';
  String _language = 'english';
  double _marks = 1;
  double _negative = 0.25;
  int? _minutes; // null = auto (1.2 min per question)
  bool _sections = true;
  bool _answerKey = true;
  bool _explanations = true;
  bool _omr = true;
  bool _busy = false;

  static const _counts = [10, 25, 50, 75, 100];

  int get _autoMinutes => (_count * 1.2).ceil();

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final res = await context.read<ApiService>().get('/users/me');
      final me = Map<String, dynamic>.from(res.data['data'] as Map);
      if (!mounted) return;
      setState(() {
        if (_exam.text.isEmpty) _exam.text = '${me['exam'] ?? ''}';
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _title.dispose();
    _exam.dispose();
    _topicCtrl.dispose();
    super.dispose();
  }

  void _addTopic(String t) {
    t = t.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.isEmpty) return;
    if (_topics.length >= 10) {
      showTgSnack(context, 'Up to 10 topics per paper');
      return;
    }
    if (_topics.any((x) => x.toLowerCase() == t.toLowerCase())) return;
    setState(() => _topics.add(t.length > 80 ? t.substring(0, 80) : t));
    _topicCtrl.clear();
  }

  Future<void> _generate() async {
    if (_topicCtrl.text.trim().isNotEmpty) _addTopic(_topicCtrl.text);
    setState(() => _busy = true);
    try {
      final res = await context.read<ApiService>().post('/papers/generate', {
        'title': _title.text.trim(),
        'exam': _exam.text.trim(),
        'topics': _topics,
        'count': _count,
        'difficulty': _difficulty,
        'language': _language,
        'marks': _marks,
        'negative': _negative,
        'minutes': _minutes ?? _autoMinutes,
        'sections': _sections,
        'answer_key': _answerKey,
        'explanations': _explanations,
        'omr': _omr,
      });
      if (!mounted) return;
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      final nav = Navigator.of(context);
      await openSavedPaper(context, d);
      if (mounted) nav.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (!await handleProError(context, e) && mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Widget _label(String text, {String? hint}) {
    final c = context.tg;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
        if (hint != null) Text(hint, style: tgStyle(12.5, color: c.sub)),
      ]),
    );
  }

  Widget _choices<T>(List<(T, String)> items, T value, ValueChanged<T> onPick) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (v, label) in items)
            ChoiceChip(
              label: Text(label),
              selected: v == value,
              onSelected: _busy ? null : (_) => setState(() => onPick(v)),
            ),
        ],
      );

  Widget _switch(String title, String subtitle, bool value, ValueChanged<bool> onChanged) => SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: tgStyle(14.5, w: FontWeight.w600, color: context.tg.text)),
        subtitle: Text(subtitle, style: tgStyle(12.5, color: context.tg.sub)),
        value: value,
        activeThumbColor: kPaperColor,
        onChanged: _busy ? null : (v) => setState(() => onChanged(v)),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final minutes = _minutes ?? _autoMinutes;
    final penalty = _marks * negativeFraction(_negative);
    String n(double v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(2);
    return Scaffold(
      appBar: AppBar(title: const Text('Design a paper')),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.divider))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$_count questions · ${n(_count * _marks)} marks · $minutes min',
                style: tgStyle(12.5, w: FontWeight.w600, color: c.sub)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy || widget.leftToday <= 0 ? null : _generate,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: kPaperColor),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.auto_awesome),
                label: Text(_busy
                    ? 'AI is writing your paper…'
                    : widget.leftToday <= 0
                        ? 'No new papers left today'
                        : 'Create paper with AI'),
              ),
            ),
          ]),
        ),
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 24),
          children: [
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Paper'),
                TextField(
                  controller: _title,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. Practice Paper 1', counterText: ''),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _exam,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Exam', hintText: 'e.g. SSC CGL, GATE CSE, UPSC', counterText: ''),
                ),
              ]),
            ),
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Topics', hint: 'Each topic becomes a section. Leave empty for the full syllabus.'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in _topics) InputChip(label: Text(t), onDeleted: () => setState(() => _topics.remove(t))),
                ]),
                if (_topics.isNotEmpty) const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _topicCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: _addTopic,
                      decoration: const InputDecoration(hintText: 'Add a topic, e.g. Indian Polity', isDense: true),
                    ),
                  ),
                  IconButton.filledTonal(onPressed: () => _addTopic(_topicCtrl.text), icon: const Icon(Icons.add)),
                ]),
              ]),
            ),
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Questions'),
                _choices([for (final x in _counts) (x, '$x')], _count, (v) => _count = v),
                const SizedBox(height: 16),
                _label('Difficulty'),
                _choices(const [('easy', 'Easy'), ('mixed', 'Like the real exam'), ('hard', 'Hard')], _difficulty,
                    (v) => _difficulty = v),
                const SizedBox(height: 16),
                _label('Language'),
                _choices(const [('english', 'English'), ('hindi', 'हिंदी'), ('hinglish', 'Hinglish')], _language,
                    (v) => _language = v),
              ]),
            ),
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Marking'),
                Text('Marks per question', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
                const SizedBox(height: 6),
                _choices(const [(1.0, '1'), (2.0, '2'), (4.0, '4')], _marks, (v) => _marks = v),
                const SizedBox(height: 12),
                Text('Negative marking', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
                const SizedBox(height: 6),
                _choices(const [(0.0, 'None'), (0.25, '¼'), (0.33, '⅓'), (0.5, '½')], _negative, (v) => _negative = v),
                const SizedBox(height: 6),
                Text(
                  penalty > 0
                      ? '+${n(_marks)} for a right answer, −${n(penalty)} for a wrong one'
                      : '+${n(_marks)} for a right answer, no penalty',
                  style: tgStyle(12.5, color: c.sub),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Text('Time', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
                  const Spacer(),
                  Text(_minutes == null ? '$minutes min (auto)' : '$minutes min',
                      style: tgStyle(13.5, w: FontWeight.w700, color: c.text)),
                ]),
                Slider(
                  value: minutes.clamp(5, 180).toDouble(),
                  min: 5,
                  max: 180,
                  divisions: 35,
                  activeColor: kPaperColor,
                  label: '$minutes min',
                  onChanged: (v) => setState(() => _minutes = v.round()),
                ),
              ]),
            ),
            PrepCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Include in the PDF'),
                _switch('Sections by topic', 'Section A, B, C… with marks per section', _sections, (v) => _sections = v),
                _switch('OMR answer sheet', 'Bubble sheet to fill like the real exam', _omr, (v) => _omr = v),
                _switch('Answer key', 'On a separate page at the end', _answerKey, (v) => _answerKey = v),
                if (_answerKey)
                  _switch('Solutions', 'A short explanation for every answer', _explanations, (v) => _explanations = v),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
