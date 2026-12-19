import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../services/progress_service.dart';
import '../../widgets/celebrations.dart';
import '../../widgets/chat_widgets.dart' show formatDay;
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'daily_quiz_screen.dart';
import 'mock_screens.dart';
import 'prep_widgets.dart';

const _kPlanColor = Color(0xFF7C3AED);

const _kTaskTypes = <String, (String, IconData)>{
  'learn': ('Learn new', Icons.lightbulb_outline),
  'revise': ('Revise', Icons.menu_book_outlined),
  'practice': ('Flashcards', Icons.style_outlined),
  'pyq': ('PYQs', Icons.history_edu_outlined),
  'mock': ('Mock test', Icons.timer_outlined),
  'quiz': ('Quiz', Icons.quiz_outlined),
  'custom': ('My task', Icons.edit_note_rounded),
};

String _typeLabel(String t) => _kTaskTypes[t]?.$1 ?? 'Task';
IconData _typeIcon(String t) => _kTaskTypes[t]?.$2 ?? Icons.menu_book_outlined;

String _fmtMin(int m) {
  if (m < 60) return '$m min';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

List<Map<String, dynamic>> _maps(dynamic v) =>
    (v as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Weekly AI study plan (Pro). The student sets it up (topics, time, days, daily quiz, weekly test),
/// the AI writes it, and they can tick, edit, move, add tasks or ask the AI to adjust it.
class StudyPlanScreen extends StatefulWidget {
  const StudyPlanScreen({super.key});

  @override
  State<StudyPlanScreen> createState() => _StudyPlanScreenState();
}

class _StudyPlanScreenState extends State<StudyPlanScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _needsPro = false;
  bool _busy = false;
  final Set<String> _done = {};

  Map<String, dynamic>? get _plan => _data?['plan'] == null ? null : Map<String, dynamic>.from(_data!['plan'] as Map);

  @override
  void initState() {
    super.initState();
    explorePrepTool('study_plan');
    _load();
  }

  void _apply(Map<String, dynamic> d) {
    _data = d;
    _done
      ..clear()
      ..addAll(((d['plan'] as Map?)?['done'] as List? ?? []).map((e) => '$e'));
  }

  Future<void> _load({bool regenerate = false}) async {
    final api = context.read<ApiService>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = regenerate
          ? await api.post('/insights/plan', {'regenerate': true, 'action': ''})
          : await api.get('/insights/plan', params: {'v': '2'});
      if (mounted) setState(() => _apply(Map<String, dynamic>.from(res.data['data'] as Map)));
    } catch (e) {
      if (!mounted) return;
      if (isProRequiredError(e)) {
        setState(() => _needsPro = true);
      } else if (_data != null) {
        showTgSnack(context, apiErrorMessage(e));
      } else {
        setState(() => _error = apiErrorMessage(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sends a plan action; the server answers with the full screen data.
  Future<bool> _post(Map<String, dynamic> body, {String? working}) async {
    setState(() => _busy = true);
    if (working != null) showTgSnack(context, working);
    try {
      final res = await context.read<ApiService>().post('/insights/plan', body);
      if (!mounted) return false;
      setState(() => _apply(Map<String, dynamic>.from(res.data['data'] as Map)));
      return true;
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(String id, bool done, {int? day, Offset? at}) async {
    final plan = _data!['plan'] as Map;
    setState(() => done ? _done.add(id) : _done.remove(id));
    if (done) {
      HapticFeedback.lightImpact();
      if (at != null) showConfetti(context, at: at, count: 26, power: 0.5);
    }
    try {
      final res = await context.read<ApiService>().post('/insights/plan', {'plan_id': plan['id'], 'key': id, 'done': done});
      if (!mounted) return;
      final progress = (res.data['data']['progress'] as num?)?.toInt() ?? 0;
      setState(() => plan['progress'] = progress);
      if (done) await _reward(plan, id, day, at, progress);
    } catch (e) {
      if (!mounted) return;
      setState(() => done ? _done.remove(id) : _done.add(id));
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  /// XP and badges for a ticked task (once per task), plus bigger moments for a full day and a full week.
  Future<void> _reward(Map plan, String id, int? day, Offset? at, int progress) async {
    final p = ProgressService.instance;
    if (!await p.markOnce('task:${plan['id']}:$id')) return;
    var dayComplete = false;
    if (day != null) {
      final tasks = _maps(_maps(plan['days'])[day]['tasks']);
      dayComplete = tasks.isNotEmpty && tasks.every((t) => _done.contains('${t['id']}')) &&
          await p.markOnce('day:${plan['id']}:$day');
    }
    final r = await p.taskDone(dayComplete: dayComplete);
    final weekDone = progress >= 100 && await p.markOnce('week:${plan['id']}');
    if (!mounted) return;
    if (weekDone) {
      showConfetti(context, count: 140, power: 1.2);
      showTgSnack(context, '🏆 Whole week done! Amazing work.');
    } else if (dayComplete) {
      showConfetti(context, count: 90);
      showTgSnack(context, '🎉 Day complete! +${Xp.dayDone} bonus XP');
    }
    await celebrate(context, r, at: at);
  }

  Future<void> _openSetup() async {
    final d = _data;
    if (d == null) return;
    final result = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      builder: (_) => PlanSetupScreen(
        settings: Map<String, dynamic>.from(d['settings'] as Map),
        suggestions: (d['suggestions'] as List? ?? []).map((e) => '$e').toList(),
        quizKind: '${d['quiz_kind']}',
        exam: '${d['exam'] ?? ''}',
        hasPlan: d['plan'] != null,
        buildsLeft: (d['builds_left'] as num?)?.toInt() ?? 0,
      ),
    ));
    if (result != null && mounted) setState(() => _apply(result));
  }

  // ---- Task actions ----

  void _startTask(Map<String, dynamic> t) {
    final type = '${t['type']}';
    final Widget screen;
    if (type == 'quiz' && t['quiz'] == 'current_affairs') {
      screen = const DailyQuizScreen();
    } else {
      screen = MockHomeScreen(
        initialTopic: '${t['topic'] ?? ''}'.isEmpty ? null : '${t['topic']}',
        initialCount: (t['count'] as num?)?.toInt() ?? (type == 'quiz' ? 10 : 30),
      );
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _taskMenu(Map<String, dynamic> t, int dayIndex) async {
    final plan = _plan!;
    final days = _maps(plan['days']);
    final startable = t['type'] == 'quiz' || t['type'] == 'mock';
    await showTgActions(context, title: '${t['title']}', actions: [
      if (startable) TgAction(Icons.play_arrow_rounded, t['type'] == 'quiz' ? 'Start quiz' : 'Start test', () => _startTask(t)),
      TgAction(Icons.edit_outlined, 'Edit task', () async {
        final edited = await _editTask(context, initial: t);
        if (edited != null) {
          await _post({'action': 'edit', 'plan_id': plan['id'], 'op': 'update', 'task_id': t['id'], ...edited});
        }
      }),
      TgAction(Icons.drive_file_move_outline, 'Move to another day', () async {
        await showTgActions(context, title: 'Move to…', actions: [
          for (var i = 0; i < days.length; i++)
            if (i != dayIndex)
              TgAction(Icons.calendar_today_outlined, '${days[i]['day']}',
                  () => _post({'action': 'edit', 'plan_id': plan['id'], 'op': 'move', 'task_id': t['id'], 'to_day': i}),
                  subtitle: days[i]['rest'] == true ? 'Rest day' : '${days[i]['focus']}'),
        ]);
      }),
      TgAction(Icons.delete_outline, 'Remove task', () async {
        final ok = await confirmTg(context, title: 'Remove this task?', message: '${t['title']}', confirmLabel: 'Remove');
        if (ok) await _post({'action': 'edit', 'plan_id': plan['id'], 'op': 'delete', 'task_id': t['id']});
      }, danger: true),
    ]);
  }

  Future<void> _addTask(int dayIndex) async {
    final added = await _editTask(context);
    if (added != null) {
      await _post({'action': 'edit', 'plan_id': _plan!['id'], 'op': 'add', 'day': dayIndex, ...added});
    }
  }

  Future<void> _renameFocus(int dayIndex, String current) async {
    final ctrl = TextEditingController(text: current == 'Rest day' ? '' : current);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Day's focus"),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. Indian Polity'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) await _post({'action': 'edit', 'plan_id': _plan!['id'], 'op': 'focus', 'day': dayIndex, 'focus': v});
  }

  Future<void> _askAi() async {
    final plan = _plan!;
    final left = (plan['adjusts_left'] as num?)?.toInt() ?? 0;
    final instruction = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AdjustSheet(left: left),
    );
    if (instruction == null || instruction.trim().isEmpty || !mounted) return;
    await _post({'action': 'adjust', 'plan_id': plan['id'], 'instruction': instruction.trim()},
        working: 'AI is adjusting your plan…');
  }

  Future<void> _rebuild() async {
    final ok = await confirmTg(context,
        title: 'Build a new plan?',
        message: 'AI makes a fresh 7-day plan from your setup and latest results. Ticks on this plan are not carried over.',
        confirmLabel: 'Build new plan');
    if (ok) await _post({'regenerate': true, 'action': ''}, working: 'Building a new plan…');
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Study plan'),
        actions: [
          if (_data != null && !_needsPro)
            IconButton(tooltip: 'Plan setup', icon: const Icon(Icons.tune_rounded), onPressed: _busy ? null : _openSetup),
          if (plan != null)
            PopupMenuButton<String>(
              onSelected: (v) => v == 'rebuild' ? _rebuild() : null,
              itemBuilder: (_) => const [PopupMenuItem(value: 'rebuild', child: Text('Build a new plan'))],
            ),
        ],
      ),
      body: _needsPro
          ? TgEmptyState(
              icon: Icons.event_note_outlined,
              color: _kPlanColor,
              title: 'Your personal study plan',
              message: 'Pick your topics, time and study days. AI builds a 7-day plan with a daily quiz and a weekly test, and you can change anything.',
              actionLabel: 'See Pro plans',
              onAction: () async {
                if (await showProSheet(context) && mounted) {
                  setState(() => _needsPro = false);
                  _load();
                }
              },
            )
          : _data == null
              ? (_error != null
                  ? TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load plan", message: _error,
                      actionLabel: 'Try again', onAction: _load)
                  : const Center(child: CircularProgressIndicator()))
              : plan == null
                  ? _intro()
                  : RefreshIndicator(onRefresh: _load, child: _planView(plan)),
    );
  }

  Widget _intro() {
    final c = context.tg;
    return ListView(
      padding: EdgeInsets.fromLTRB(0, 24, 0, 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        const Center(
          child: CircleAvatar(radius: 38, backgroundColor: Color(0x1A7C3AED), child: Icon(Icons.event_note_rounded, size: 38, color: _kPlanColor)),
        ),
        const SizedBox(height: 16),
        Text('Plan your week with AI', textAlign: TextAlign.center, style: tgStyle(21, w: FontWeight.w800, color: c.text)),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 8, 32, 20),
          child: Text('Tell us what you want to cover and how much time you have. You can change everything later.',
              textAlign: TextAlign.center, style: tgStyle(14, color: c.sub, height: 1.4)),
        ),
        for (final (icon, text) in const [
          (Icons.topic_outlined, 'Choose this week\'s topics'),
          (Icons.schedule_rounded, 'Set your daily time and study days'),
          (Icons.quiz_outlined, 'A short quiz every day, a test at the end of the week'),
          (Icons.edit_calendar_outlined, 'Edit, move or add tasks, or ask AI to adjust'),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 6),
            child: Row(children: [
              Icon(icon, color: _kPlanColor, size: 22),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: tgStyle(14.5, color: c.text))),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: FilledButton.icon(
            onPressed: _openSetup,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: _kPlanColor),
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Set up my plan'),
          ),
        ),
      ],
    );
  }

  Widget _planView(Map<String, dynamic> p) {
    final c = context.tg;
    final days = _maps(p['days']);
    final weekly = (p['weekly_topics'] as List? ?? []).map((e) => '$e').toList();
    final progress = (p['progress'] as num?)?.toInt() ?? 0;
    final renews = DateTime.tryParse('${p['renews_at']}')?.toLocal();
    final today = (p['today_index'] as num?)?.toInt();
    return ListView(
      padding: EdgeInsets.fromLTRB(0, 12, 0, 32 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        PrepCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('This week', style: tgStyle(17, w: FontWeight.w700, color: c.text))),
              Text('$progress% done', style: tgStyle(13.5, w: FontWeight.w700, color: accuracyColor(progress))),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress / 100,
                minHeight: 8,
                backgroundColor: c.bg,
                valueColor: AlwaysStoppedAnimation(accuracyColor(progress)),
              ),
            ),
            if ('${p['summary'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('${p['summary']}', style: tgStyle(13.5, color: c.text, height: 1.4)),
            ],
            if (weekly.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Topics this week', style: tgStyle(12, w: FontWeight.w600, color: c.sub)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final f in weekly) _TopicPill(f)]),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _busy ? null : _askAi,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('Ask AI to adjust'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _openSetup,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('Setup'),
              ),
            ]),
            if (renews != null) ...[
              const SizedBox(height: 10),
              Text('A new plan is made on ${formatDay(renews)} from your setup and how much you finish.',
                  style: tgStyle(12, color: c.hint)),
            ],
          ]),
        ),
        for (var d = 0; d < days.length; d++) _dayCard(days[d], d, today),
      ],
    );
  }

  Widget _dayCard(Map<String, dynamic> day, int d, int? today) {
    final c = context.tg;
    final tasks = _maps(day['tasks']);
    final isToday = today == d;
    final isPast = today != null && d < today;
    final rest = day['rest'] == true && tasks.isEmpty;
    final mins = tasks.fold<int>(0, (s, t) => s + ((t['minutes'] as num?)?.toInt() ?? 0));
    final doneCount = tasks.where((t) => _done.contains('${t['id']}')).length;
    return Opacity(
      opacity: isPast ? 0.7 : 1,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: isToday ? _kPlanColor : c.divider, width: isToday ? 1.6 : 1),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _renameFocus(d, '${day['focus']}'),
            child: Row(children: [
              Text('${day['day']}', style: tgStyle(15, w: FontWeight.w800, color: c.text)),
              if (isToday) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: _kPlanColor, borderRadius: BorderRadius.circular(6)),
                  child: Text('TODAY', style: tgStyle(10, w: FontWeight.w800, color: Colors.white)),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Text(rest ? 'Rest day' : '${day['focus']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: tgStyle(13.5, w: FontWeight.w600, color: rest ? c.sub : kPrimary)),
              ),
              if (!rest)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text('$doneCount/${tasks.length} · ${_fmtMin(mins)}', style: tgStyle(12, color: c.sub)),
                ),
            ]),
          ),
          if (rest)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Take a break and recharge 😌', style: tgStyle(13.5, color: c.sub)),
            ),
          for (final t in tasks) _taskRow(t, d),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _addTask(d),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add task'),
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), visualDensity: VisualDensity.compact),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _taskRow(Map<String, dynamic> t, int d) {
    final c = context.tg;
    final id = '${t['id']}';
    final done = _done.contains(id);
    final type = '${t['type']}';
    final startable = type == 'quiz' || type == 'mock';
    return InkWell(
      onTap: _busy ? null : () => _taskMenu(t, d),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(_typeIcon(type), color: done ? c.hint : (startable ? _kPlanColor : kPrimary), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t['title']}',
                  style: tgStyle(14, color: done ? c.hint : c.text)
                      .copyWith(decoration: done ? TextDecoration.lineThrough : null)),
              const SizedBox(height: 2),
              Text('${_fmtMin((t['minutes'] as num?)?.toInt() ?? 0)} · ${_typeLabel(type)}', style: tgStyle(12, color: c.sub)),
            ]),
          ),
          if (startable && !done)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ActionChip(
                label: const Text('Start'),
                avatar: const Icon(Icons.play_arrow_rounded, size: 16),
                visualDensity: VisualDensity.compact,
                onPressed: () => _startTask(t),
              ),
            ),
          _CheckBubble(done: done, onChanged: (v, at) => _toggle(id, v, day: d, at: at)),
        ]),
      ),
    );
  }
}

class _TopicPill extends StatelessWidget {
  final String text;
  const _TopicPill(this.text);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: _kPlanColor.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: tgStyle(12, w: FontWeight.w600, color: _kPlanColor)),
      );
}

/// Add or edit a task: name, time and kind. Returns {title, minutes, type} or null.
Future<Map<String, dynamic>?> _editTask(BuildContext context, {Map<String, dynamic>? initial}) {
  final title = TextEditingController(text: '${initial?['title'] ?? ''}');
  var minutes = (initial?['minutes'] as num?)?.toInt() ?? 30;
  var type = '${initial?['type'] ?? 'custom'}';
  final auto = initial?['auto'] == true;
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text(initial == null ? 'Add a task' : 'Edit task'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: title,
              autofocus: initial == null,
              maxLength: 160,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Task', hintText: 'e.g. Solve 20 PYQs on Polity'),
            ),
            Text('Time', style: tgStyle(13, w: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in const [10, 15, 20, 30, 45, 60, 90, 120])
                ChoiceChip(label: Text(_fmtMin(m)), selected: minutes == m, onSelected: (_) => setD(() => minutes = m)),
            ]),
            if (!auto) ...[
              const SizedBox(height: 12),
              Text('Kind', style: tgStyle(13, w: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final k in const ['custom', 'learn', 'revise', 'practice', 'pyq', 'mock'])
                  ChoiceChip(
                    avatar: Icon(_typeIcon(k), size: 16),
                    label: Text(_typeLabel(k)),
                    selected: type == k,
                    onSelected: (_) => setD(() => type = k),
                  ),
              ]),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (title.text.trim().isEmpty) return;
              Navigator.pop(ctx, {'title': title.text.trim(), 'minutes': minutes, if (!auto) 'type': type});
            },
            child: Text(initial == null ? 'Add' : 'Save'),
          ),
        ],
      ),
    ),
  );
}

/// "Ask AI to adjust": quick suggestions plus free text.
class _AdjustSheet extends StatefulWidget {
  final int left;
  const _AdjustSheet({required this.left});

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  final _ctrl = TextEditingController();

  static const _quick = [
    'Make it lighter',
    'Make it more intense',
    'Add more PYQs',
    'More revision, fewer new topics',
    "I'm busy tomorrow, keep it free",
    'Shorter tasks, 30 min max',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const TgSheetHandle(),
              Row(children: [
                const Icon(Icons.auto_awesome, color: _kPlanColor),
                const SizedBox(width: 8),
                Expanded(child: Text('Ask AI to adjust', style: tgStyle(18, w: FontWeight.w800, color: c.text))),
                Text('${widget.left} left today', style: tgStyle(12, color: c.sub)),
              ]),
              const SizedBox(height: 4),
              Text('Only unfinished tasks from today on are changed. Ticked tasks stay.', style: tgStyle(12.5, color: c.sub)),
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final q in _quick)
                  ActionChip(label: Text(q), onPressed: widget.left > 0 ? () => Navigator.pop(context, q) : null),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: _ctrl,
                maxLength: 300,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Or type it: "I have a coaching test on Friday", "add Geography"…',
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _kPlanColor),
                  onPressed: widget.left > 0 ? () => Navigator.pop(context, _ctrl.text) : null,
                  child: Text(widget.left > 0 ? 'Adjust my plan' : 'No AI changes left today'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Plan setup. Easy part: topics, time, days, quiz and test. Advanced: intensity, task kinds, goal.
/// Pops with the server's screen data after saving or building.
class PlanSetupScreen extends StatefulWidget {
  final Map<String, dynamic> settings;
  final List<String> suggestions;
  final String quizKind;
  final String exam;
  final bool hasPlan;
  final int buildsLeft;

  const PlanSetupScreen({
    super.key,
    required this.settings,
    required this.suggestions,
    required this.quizKind,
    required this.exam,
    required this.hasPlan,
    required this.buildsLeft,
  });

  @override
  State<PlanSetupScreen> createState() => _PlanSetupScreenState();
}

class _PlanSetupScreenState extends State<PlanSetupScreen> {
  final _topicCtrl = TextEditingController();
  final _goalCtrl = TextEditingController();
  late List<String> _topics;
  late int _minutes;
  late Set<int> _days;
  late String _intensity;
  late Set<String> _types;
  late bool _quiz;
  late String _quizKind;
  late bool _test;
  bool _saving = false;

  static const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    final s = widget.settings;
    _topics = (s['weekly_topics'] as List? ?? []).map((e) => '$e').toList();
    _minutes = (s['daily_minutes'] as num?)?.toInt() ?? 180;
    _days = (s['study_days'] as List? ?? [1, 2, 3, 4, 5, 6, 7]).map((e) => (e as num).toInt()).toSet();
    _intensity = '${s['intensity'] ?? 'balanced'}';
    _types = (s['task_types'] as List? ?? ['learn', 'revise', 'practice', 'pyq', 'mock']).map((e) => '$e').toSet();
    _quiz = s['daily_quiz'] != false;
    _quizKind = '${s['quiz_kind'] ?? 'auto'}';
    _test = s['weekly_test'] != false;
    _goalCtrl.text = '${s['goal'] ?? ''}';
  }

  @override
  void dispose() {
    _topicCtrl.dispose();
    _goalCtrl.dispose();
    super.dispose();
  }

  void _addTopic(String t) {
    t = t.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.isEmpty) return;
    if (_topics.length >= 8) {
      showTgSnack(context, 'Up to 8 topics a week');
      return;
    }
    if (_topics.any((x) => x.toLowerCase() == t.toLowerCase())) return;
    setState(() => _topics.add(t.length > 60 ? t.substring(0, 60) : t));
    _topicCtrl.clear();
  }

  Map<String, dynamic> get _settings => {
        'weekly_topics': _topics,
        'daily_minutes': _minutes,
        'study_days': (_days.toList()..sort()),
        'intensity': _intensity,
        'task_types': _types.toList(),
        'daily_quiz': _quiz,
        'quiz_kind': _quizKind,
        'weekly_test': _test,
        'goal': _goalCtrl.text.trim(),
      };

  Future<void> _submit({required bool build}) async {
    if (_days.isEmpty) {
      showTgSnack(context, 'Pick at least one study day');
      return;
    }
    if (_types.isEmpty) {
      showTgSnack(context, 'Pick at least one kind of task');
      return;
    }
    setState(() => _saving = true);
    try {
      final res = await context.read<ApiService>().post('/insights/plan', {
        'action': build ? 'setup' : 'settings',
        'settings': _settings,
      });
      if (!mounted) return;
      Navigator.pop(context, Map<String, dynamic>.from(res.data['data'] as Map));
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showTgSnack(context, apiErrorMessage(e));
      }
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

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final resolvedKind = _quizKind == 'auto' || widget.quizKind != 'current_affairs' ? widget.quizKind : _quizKind;
    final suggestions = widget.suggestions.where((s) => !_topics.any((t) => t.toLowerCase() == s.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Plan setup')),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.divider))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving || widget.buildsLeft <= 0 ? null : () => _submit(build: true),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: _kPlanColor),
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.auto_awesome),
                label: Text(_saving
                    ? 'AI is building your plan…'
                    : widget.buildsLeft <= 0
                        ? 'No new plans left today'
                        : (widget.hasPlan ? 'Build a new plan with AI' : 'Generate my plan with AI')),
              ),
            ),
            if (widget.hasPlan)
              TextButton(
                onPressed: _saving ? null : () => _submit(build: false),
                child: const Text('Save for next week (keep this plan)'),
              ),
          ]),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          PrepCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Topics this week', hint: 'Leave empty and AI picks your weakest topics.'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in _topics)
                  InputChip(label: Text(t), onDeleted: () => setState(() => _topics.remove(t))),
              ]),
              if (_topics.isNotEmpty) const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _topicCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: _addTopic,
                    decoration: const InputDecoration(hintText: 'Add a topic, e.g. Modern History', isDense: true),
                  ),
                ),
                IconButton.filledTonal(onPressed: () => _addTopic(_topicCtrl.text), icon: const Icon(Icons.add)),
              ]),
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Suggested for you', style: tgStyle(12, w: FontWeight.w600, color: c.sub)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final s in suggestions.take(10))
                    ActionChip(avatar: const Icon(Icons.add, size: 16), label: Text(s), onPressed: () => _addTopic(s)),
                ]),
              ],
            ]),
          ),
          PrepCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Time per day', hint: _fmtMin(_minutes)),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in const [30, 60, 90, 120, 180, 240, 360])
                  ChoiceChip(label: Text(_fmtMin(m)), selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
              ]),
              Slider(
                value: _minutes.toDouble(),
                min: 30,
                max: 600,
                divisions: 38,
                label: _fmtMin(_minutes),
                onChanged: (v) => setState(() => _minutes = v.round()),
              ),
            ]),
          ),
          PrepCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Study days',
                  hint: _days.length == 7
                      ? 'Every day'
                      : 'Rest on ${[for (var i = 1; i <= 7; i++) if (!_days.contains(i)) _dayNames[i - 1]].join(', ')}'),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (var i = 1; i <= 7; i++)
                  Semantics(
                    button: true,
                    selected: _days.contains(i),
                    label: _dayNames[i - 1],
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _days.contains(i) ? _days.remove(i) : _days.add(i)),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _days.contains(i) ? _kPlanColor : Colors.transparent,
                          border: Border.all(color: _days.contains(i) ? _kPlanColor : c.divider),
                        ),
                        child: Text(_dayLetters[i - 1],
                            style: tgStyle(14, w: FontWeight.w700, color: _days.contains(i) ? Colors.white : c.sub)),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
          PrepCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Quizzes & tests'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _quiz,
                onChanged: (v) => setState(() => _quiz = v),
                secondary: const Icon(Icons.quiz_outlined, color: _kPlanColor),
                title: const Text('Daily quiz'),
                subtitle: Text(resolvedKind == 'current_affairs'
                    ? '10 min of current affairs every study day'
                    : "10 questions on each day's topic"),
              ),
              // Current affairs only for exams that test it (widget.quizKind is the server's choice for the exam).
              if (_quiz && widget.quizKind == 'current_affairs')
                Padding(
                  padding: const EdgeInsets.only(right: 8, bottom: 6),
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'auto', label: Text('Auto')),
                      ButtonSegment(value: 'current_affairs', label: Text('Current affairs')),
                      ButtonSegment(value: 'topic', label: Text('Topic')),
                    ],
                    selected: {_quizKind},
                    onSelectionChanged: (s) => setState(() => _quizKind = s.first),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _test,
                onChanged: (v) => setState(() => _test = v),
                secondary: const Icon(Icons.timer_outlined, color: _kPlanColor),
                title: const Text('Weekly test'),
                subtitle: const Text("30 questions on this week's topics, on your last study day"),
              ),
            ]),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.divider)),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: const Icon(Icons.tune_rounded, color: _kPlanColor),
                title: Text('Advanced', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                subtitle: Text('Intensity, kinds of tasks, your goal', style: tgStyle(12.5, color: c.sub)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Intensity', style: tgStyle(13.5, w: FontWeight.w600, color: c.text)),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'light', label: Text('Light'), icon: Icon(Icons.spa_outlined)),
                      ButtonSegment(value: 'balanced', label: Text('Balanced'), icon: Icon(Icons.balance_rounded)),
                      ButtonSegment(value: 'intense', label: Text('Intense'), icon: Icon(Icons.local_fire_department_outlined)),
                    ],
                    selected: {_intensity},
                    onSelectionChanged: (s) => setState(() => _intensity = s.first),
                  ),
                  const SizedBox(height: 14),
                  Text('Kinds of tasks', style: tgStyle(13.5, w: FontWeight.w600, color: c.text)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final k in const ['learn', 'revise', 'practice', 'pyq', 'mock'])
                      FilterChip(
                        avatar: Icon(_typeIcon(k), size: 16),
                        label: Text(_typeLabel(k)),
                        selected: _types.contains(k),
                        onSelected: (v) => setState(() => v ? _types.add(k) : _types.remove(k)),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _goalCtrl,
                    maxLength: 200,
                    minLines: 1,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Goal for this week (optional)',
                      hintText: 'e.g. Finish Polity and revise Economy notes',
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.exam.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text('Planned for ${widget.exam}. Change your exam in Settings → Profile.',
                  textAlign: TextAlign.center, style: tgStyle(12, color: c.hint)),
            ),
        ],
      ),
    );
  }
}

/// Round check that pops and fills when ticked.
class _CheckBubble extends StatelessWidget {
  final bool done;
  final void Function(bool value, Offset at) onChanged;
  const _CheckBubble({required this.done, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Semantics(
      checked: done,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => onChanged(!done, d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: done ? 1 : 0, end: done ? 1 : 0),
            duration: const Duration(milliseconds: 450),
            curve: Curves.elasticOut,
            builder: (_, v, __) => AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? kSuccess : Colors.transparent,
                border: Border.all(color: done ? kSuccess : c.hint, width: 2),
                boxShadow: done ? [BoxShadow(color: kSuccess.withValues(alpha: 0.35), blurRadius: 8)] : null,
              ),
              child: Transform.scale(
                scale: v.clamp(0, 1.3).toDouble(),
                child: const Icon(Icons.check_rounded, size: 18, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}