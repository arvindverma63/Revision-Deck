import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/aspirant_profile.dart';
import '../../models/deck_model.dart';
import '../../models/schedule_model.dart';
import '../../services/api_service.dart';
import '../../services/notification_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';
import '../decks/practice_screen.dart';

class DeckBuilderScreen extends StatefulWidget {
  final String? initialTopic;

  /// When set, the screen edits this schedule instead of creating a new deck.
  final DeckSchedule? editSchedule;

  const DeckBuilderScreen({super.key, this.initialTopic, this.editSchedule});

  @override
  State<DeckBuilderScreen> createState() => _DeckBuilderScreenState();
}

class _DeckBuilderScreenState extends State<DeckBuilderScreen> {
  late final _topic = TextEditingController(text: widget.initialTopic ?? '');
  final _notes = TextEditingController();
  String _exam = 'GATE';
  int _quantity = 15;
  String _level = 'medium';
  String _language = 'english';
  String _repeat = 'once'; // once | daily | weekly
  TimeOfDay _time = const TimeOfDay(hour: 19, minute: 0);
  int _weekday = DateTime.now().weekday;
  bool _firstNow = true;
  bool _busy = false;
  String? _error;
  AspirantProfile? _profile;
  List<DeckSchedule> _schedules = [];
  bool _schedulesLoading = true;

  bool get _editing => widget.editSchedule != null;

  @override
  void initState() {
    super.initState();
    final s = widget.editSchedule;
    if (s != null) {
      _topic.text = s.topic;
      _notes.text = s.notes;
      if (s.exam.trim().isNotEmpty) _exam = s.exam.trim();
      _quantity = s.quantity.clamp(5, 30);
      _level = s.level;
      _language = s.language;
      _repeat = s.frequency;
      _time = TimeOfDay(hour: s.hour, minute: s.minute);
      _weekday = s.weekday ?? _weekday;
      _firstNow = false;
    }
    _loadContext();
    if (!_editing) _loadSchedules();
  }

  Future<void> _loadContext() async {
    final api = context.read<ApiService>();
    if (!_editing) {
      try {
        final me = await api.me();
        final exam = ((me['exam'] as String?) ?? '').trim();
        if (exam.isNotEmpty && mounted) setState(() => _exam = exam);
      } catch (_) {}
    }
    try {
      final p = await api.aspirant();
      if (!mounted) return;
      setState(() {
        _profile = p;
        if (!_editing && p != null && kAiLanguages.containsKey(p.language)) _language = p.language;
      });
    } catch (_) {}
  }

  String get _localTime => '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';

  DeckSchedule _scheduleFromForm(int id, DateTime next) => DeckSchedule(
        id: id,
        topic: _topic.text.trim(),
        exam: _exam,
        notes: _notes.text.trim(),
        quantity: _quantity,
        level: _level,
        language: _language,
        frequency: _repeat,
        localTime: _localTime,
        weekday: _repeat == 'weekly' ? _weekday : null,
        active: true,
        nextRunAt: next,
        lastDeckId: widget.editSchedule?.lastDeckId,
      );

  Map<String, dynamic> _schedulePayload(DateTime first) => {
        'topic': _topic.text.trim(),
        'exam': _exam,
        'notes': _notes.text.trim(),
        'quantity': _quantity,
        'level': _level,
        'language': _language,
        'frequency': _repeat,
        'local_time': _localTime,
        'weekday': _repeat == 'weekly' ? _weekday : null,
        'first_run_at': first.toUtc().toIso8601String(),
      };

  Future<void> _saveEdit() async {
    FocusScope.of(context).unfocus();
    if (_topic.text.trim().isEmpty) {
      setState(() => _error = 'Enter a topic for your scheduled deck.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final s = widget.editSchedule!;
      final first = nextOccurrence(hour: _time.hour, minute: _time.minute, weekday: _repeat == 'weekly' ? _weekday : null);
      await context.read<ApiService>().post('/schedules/update', {'id': s.id, ..._schedulePayload(first)});
      final updated = _scheduleFromForm(s.id, first);
      await NotificationService.instance.scheduleReminder(updated);
      if (!mounted) return;
      showTgSnack(context, 'Schedule updated');
      Navigator.pop(context, updated);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = apiErrorMessage(e);
        });
      }
    }
  }

  Future<void> _loadSchedules() async {
    try {
      final res = await context.read<ApiService>().get('/schedules/list');
      if (!mounted) return;
      setState(() {
        _schedules = (res.data['data'] as List)
            .map((j) => DeckSchedule.fromJson(Map<String, dynamic>.from(j as Map)))
            .toList();
        _schedulesLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _schedulesLoading = false);
    }
  }

  List<String> get _topicIdeas {
    final weak = _profile?.weakSubjects ?? const <String>[];
    final all = kExamSubjects[_exam] ?? const <String>[];
    return [...weak, ...all.where((s) => !weak.contains(s))].take(6).toList();
  }

  // ─── Actions ───────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>?> _generateDeck({
    required String topic,
    required String exam,
    required String notes,
    required int quantity,
    required String level,
    required String language,
  }) async {
    final api = context.read<ApiService>();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _GeneratingDialog(quantity: quantity, topic: topic.isEmpty ? 'your notes' : topic),
    );
    try {
      final res = await api.post('/ai/generate-deck', {
        'topic': topic,
        'exam': exam,
        'notes': notes,
        'quantity': quantity,
        'level': level,
        'language': language,
      });
      ApiService.decksChanged.value++;
      return Map<String, dynamic>.from(res.data['data'] as Map);
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final topic = _topic.text.trim();
    final notes = _notes.text.trim();
    if (topic.isEmpty && (notes.isEmpty || _repeat != 'once')) {
      setState(() => _error = _repeat == 'once'
          ? 'Enter a topic or paste some study material.'
          : 'Enter a topic for your scheduled deck.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = context.read<ApiService>();
    try {
      if (_repeat != 'once') {
        final first = nextOccurrence(
          hour: _time.hour,
          minute: _time.minute,
          weekday: _repeat == 'weekly' ? _weekday : null,
        );
        final res = await api.post('/schedules/create', _schedulePayload(first));
        final id = (res.data['data']['id'] as num).toInt();
        final schedule = _scheduleFromForm(id, first);
        final allowed = await NotificationService.instance.requestPermission();
        await NotificationService.instance.scheduleReminder(schedule);
        if (!mounted) return;
        setState(() => _schedules = [schedule, ..._schedules]);
        if (NotificationService.instance.supported && !allowed) {
          showTgSnack(context, 'Schedule saved. Turn on notifications in phone settings to get reminders.');
        }
      }

      if (_repeat == 'once' || _firstNow) {
        final deck = await _generateDeck(
            topic: topic, exam: _exam, notes: notes, quantity: _quantity, level: _level, language: _language);
        if (deck != null && mounted) await _showReady(deck);
      } else if (mounted) {
        showTgSnack(context, 'Scheduled. Your first deck arrives ${_repeatLabel()}.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _repeatLabel() {
    final t = formatClock(_time.hour, _time.minute);
    return _repeat == 'weekly' ? 'on ${kWeekdays[_weekday - 1]} at $t' : 'at $t';
  }

  Future<void> _showReady(Map<String, dynamic> d) async {
    final deck = DeckModel(
      id: (d['deck_id'] as num).toInt(),
      userId: ApiService.currentUid ?? '',
      title: d['title'] as String,
      exam: (d['exam'] ?? _exam) as String,
      subject: (d['subject'] ?? '') as String,
      isPublic: false,
      cardCount: (d['card_count'] as num).toInt(),
    );
    final practise = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TgSheetHandle(),
              const SizedBox(height: 12),
              const PopIn(
                child: TgAvatar(name: 'ok', size: 72, icon: Icons.check_rounded,
                    colors: [Color(0xFFA0DE7E), Color(0xFF54CB68)]),
              ),
              const SizedBox(height: 14),
              Text('Deck ready', style: tgStyle(20, w: FontWeight.w500)),
              const SizedBox(height: 4),
              Text('${deck.cardCount} cards · ${deck.title}',
                  textAlign: TextAlign.center, style: tgStyle(15, color: context.tg.sub)),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Practise now'),
                ),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Later')),
            ],
          ),
        ),
      ),
    );
    if (practise == true && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => PracticeScreen(deck: deck, canEdit: true)));
    }
  }

  Future<void> _toggleSchedule(DeckSchedule s, bool active) async {
    setState(() => _schedules = [for (final x in _schedules) x.id == s.id ? x.copyWith(active: active) : x]);
    try {
      await context.read<ApiService>().post('/schedules/update', {'id': s.id, 'active': active});
      active
          ? await NotificationService.instance.scheduleReminder(s.copyWith(active: true))
          : await NotificationService.instance.cancelReminder(s.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _schedules = [for (final x in _schedules) x.id == s.id ? x.copyWith(active: !active) : x]);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _editSchedule(DeckSchedule s) async {
    final updated = await Navigator.push<DeckSchedule>(
      context,
      MaterialPageRoute(builder: (_) => DeckBuilderScreen(editSchedule: s)),
    );
    if (updated != null && mounted) {
      setState(() => _schedules = [for (final x in _schedules) x.id == updated.id ? updated : x]);
    }
  }

  Future<void> _deleteSchedule(DeckSchedule s) async {
    final ok = await confirmTg(context,
        title: 'Delete schedule',
        message: 'Stop creating "${s.topic}" decks? Decks already created stay in My decks.',
        confirmLabel: 'Delete',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await context.read<ApiService>().post('/schedules/delete', {'id': s.id});
      await NotificationService.instance.cancelReminder(s.id);
      if (mounted) setState(() => _schedules.removeWhere((x) => x.id == s.id));
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _generateNow(DeckSchedule s) async {
    try {
      final deck = await _generateDeck(
          topic: s.topic, exam: s.exam, notes: s.notes, quantity: s.quantity, level: s.level, language: s.language);
      if (deck != null && mounted) await _showReady(deck);
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  // ─── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: Text(_editing ? 'Edit schedule' : 'AI deck builder')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          FadeSlideIn(
            child: Container(
              color: c.surface,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Row(
                children: [
                  const PopIn(
                    child: TgAvatar(name: 'deck', size: 52, icon: Icons.auto_awesome,
                        colors: [Color(0xFF82B1FF), Color(0xFF665FFF)]),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_editing ? 'Edit scheduled deck' : 'Build a deck with AI',
                            style: tgStyle(17, w: FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text(
                            _editing
                                ? 'Changes apply to future decks. Decks already created stay as they are.'
                                : 'Pick a topic, level and language, then get it once or on a daily/weekly schedule.',
                            style: tgStyle(14, color: c.sub)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TgSection(
            header: 'What to study',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: TextField(
                  controller: _topic,
                  textCapitalization: TextCapitalization.sentences,
                  style: tgStyle(16),
                  decoration: const InputDecoration(labelText: 'Topic', hintText: 'e.g. Paging in operating systems'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final idea in _topicIdeas)
                      ActionChip(
                        label: Text(idea),
                        labelStyle: tgStyle(13, color: _topic.text == idea ? kPrimary : c.text),
                        backgroundColor: _topic.text == idea ? kPrimary.withValues(alpha: 0.12) : c.bg,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        onPressed: () => setState(() => _topic.text = idea),
                      ),
                  ],
                ),
              ),
              TgSettingsRow(
                icon: Icons.school_outlined,
                title: 'Exam',
                value: _exam,
                onTap: () async {
                  final v = await pickExam(context, _exam);
                  if (v != null) setState(() => _exam = v);
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: TextField(
                  controller: _notes,
                  minLines: 2,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  style: tgStyle(15, height: 1.4),
                  decoration: const InputDecoration(
                    labelText: 'Your material (optional)',
                    hintText: 'Paste notes, a syllabus section or key points to base the cards on',
                    alignLabelWithHint: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TgSection(
            header: 'Deck settings',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 16, 0),
                child: Row(
                  children: [
                    Icon(Icons.style_outlined, color: c.sub),
                    const SizedBox(width: 28),
                    Expanded(child: Text('Number of cards', style: tgStyle(16))),
                    Text('$_quantity', style: tgStyle(16, w: FontWeight.w500, color: kPrimary)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(60, 0, 8, 4),
                child: Slider(
                  value: _quantity.toDouble(),
                  min: 5,
                  max: 30,
                  divisions: 5,
                  label: '$_quantity',
                  onChanged: (v) => setState(() => _quantity = v.round()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Level', style: tgStyle(14, w: FontWeight.w500, color: c.sub)),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: [
                          for (final e in kDeckLevels.entries) ButtonSegment(value: e.key, label: Text(e.value)),
                        ],
                        selected: {_level},
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          selectedBackgroundColor: kPrimary.withValues(alpha: 0.12),
                          selectedForegroundColor: kPrimary,
                          textStyle: tgStyle(14, w: FontWeight.w500),
                        ),
                        onSelectionChanged: (s) => setState(() => _level = s.first),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text('Card language', style: tgStyle(14, w: FontWeight.w500, color: c.sub)),
                        const Spacer(),
                        if (_profile != null && _language == _profile!.language)
                          Text('from your profile', style: tgStyle(12.5, color: c.hint)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'english', label: Text('English')),
                          ButtonSegment(value: 'hinglish', label: Text('Hinglish')),
                          ButtonSegment(value: 'hindi', label: Text('हिंदी')),
                        ],
                        selected: {_language},
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          selectedBackgroundColor: kPrimary.withValues(alpha: 0.12),
                          selectedForegroundColor: kPrimary,
                          textStyle: tgStyle(14, w: FontWeight.w500),
                        ),
                        onSelectionChanged: (s) => setState(() => _language = s.first),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TgSection(
            header: 'Repeat',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: [
                      if (!_editing)
                        const ButtonSegment(value: 'once', icon: Icon(Icons.bolt, size: 18), label: Text('Once')),
                      const ButtonSegment(value: 'daily', icon: Icon(Icons.today, size: 18), label: Text('Daily')),
                      const ButtonSegment(value: 'weekly', icon: Icon(Icons.date_range, size: 18), label: Text('Weekly')),
                    ],
                    selected: {_repeat},
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: kPrimary.withValues(alpha: 0.12),
                      selectedForegroundColor: kPrimary,
                      textStyle: tgStyle(14, w: FontWeight.w500),
                    ),
                    onSelectionChanged: (s) => setState(() {
                      _repeat = s.first;
                      _error = null;
                    }),
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: _repeat == 'once' ? const SizedBox(width: double.infinity) : _scheduleOptions(),
              ),
            ],
          ),
          TgFootnote(_repeat == 'once'
              ? 'The deck is saved to My decks as soon as it is ready.'
              : 'A fresh deck is created ${_repeatLabel()} and you get a reminder to solve it. '
                  'It also appears in Notifications.'),
          if (_error != null)
            FadeSlideIn(
              child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: TgInlineError(_error!)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.icon(
              onPressed: _busy ? null : (_editing ? _saveEdit : _submit),
              icon: _busy
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(_editing ? Icons.check : (_repeat == 'once' ? Icons.auto_awesome : Icons.event_repeat),
                      size: 20),
              label: Text(_editing ? 'Save changes' : (_repeat == 'once' ? 'Generate deck' : 'Save schedule')),
            ),
          ),
          const SizedBox(height: 20),
          if (!_editing) _schedulesSection(),
        ],
      ),
    );
  }

  Widget _scheduleOptions() {
    return Column(
      children: [
        if (_repeat == 'weekly')
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var d = 1; d <= 7; d++)
                  GestureDetector(
                    onTap: () => setState(() => _weekday = d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _weekday == d ? kPrimary : context.tg.bg,
                      ),
                      child: Text(kWeekdays[d - 1].substring(0, 2),
                          style: tgStyle(13, w: FontWeight.w500, color: _weekday == d ? Colors.white : context.tg.text)),
                    ),
                  ),
              ],
            ),
          ),
        TgSettingsRow(
          icon: Icons.schedule,
          title: 'Time',
          value: formatClock(_time.hour, _time.minute),
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: _time);
            if (t != null) setState(() => _time = t);
          },
        ),
        if (!_editing)
          TgSettingsRow(
            icon: Icons.flash_on_outlined,
            title: 'Create the first deck now',
            showDivider: false,
            onTap: () => setState(() => _firstNow = !_firstNow),
            trailing: Switch(value: _firstNow, onChanged: (v) => setState(() => _firstNow = v)),
          ),
      ],
    );
  }

  Widget _schedulesSection() {
    if (_schedulesLoading) return const SizedBox.shrink();
    if (_schedules.isEmpty) {
      return const TgFootnote('No scheduled decks yet. Choose Daily or Weekly above to set one up.');
    }
    return TgSection(
      header: 'Scheduled decks',
      children: [
        for (var i = 0; i < _schedules.length; i++)
          FadeSlideIn(
            key: ValueKey('sched-${_schedules[i].id}'),
            delay: Duration(milliseconds: 40 * (i < 6 ? i : 6)),
            child: _ScheduleRow(
              schedule: _schedules[i],
              showDivider: i != _schedules.length - 1,
              onToggle: (v) => _toggleSchedule(_schedules[i], v),
              onMore: () {
                final s = _schedules[i];
                showTgActions(context, title: s.topic, actions: [
                  TgAction(Icons.edit_outlined, 'Edit schedule', () => _editSchedule(s)),
                  TgAction(Icons.auto_awesome, 'Generate a deck now', () => _generateNow(s)),
                  TgAction(Icons.delete_outline, 'Delete schedule', () => _deleteSchedule(s), danger: true),
                ]);
              },
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _topic.dispose();
    _notes.dispose();
    super.dispose();
  }
}

class _ScheduleRow extends StatelessWidget {
  final DeckSchedule schedule;
  final bool showDivider;
  final ValueChanged<bool> onToggle;
  final VoidCallback onMore;

  const _ScheduleRow({
    required this.schedule,
    required this.showDivider,
    required this.onToggle,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final s = schedule;
    return InkWell(
      onTap: onMore,
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: s.active ? 1 : 0.45,
              child: TgAvatar(
                name: s.topic,
                size: 44,
                icon: s.frequency == 'weekly' ? Icons.date_range : Icons.today,
                colors: examColors(s.exam),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
                decoration: BoxDecoration(
                  border: showDivider ? Border(bottom: BorderSide(color: c.divider, width: 0.7)) : null,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.topic, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: tgStyle(16, w: FontWeight.w500, color: s.active ? c.text : c.sub)),
                          const SizedBox(height: 2),
                          Text(s.active ? s.summary : 'Paused · ${s.summary}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(13.5, color: c.sub)),
                        ],
                      ),
                    ),
                    Switch(value: s.active, onChanged: onToggle),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GeneratingDialog extends StatelessWidget {
  final int quantity;
  final String topic;
  const _GeneratingDialog({required this.quantity, required this.topic});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Dialog(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Pulse(
                child: TgAvatar(name: 'ai', size: 64, icon: Icons.auto_awesome,
                    colors: [Color(0xFF82B1FF), Color(0xFF665FFF)]),
              ),
              const SizedBox(height: 18),
              Text('Creating your deck', style: tgStyle(18, w: FontWeight.w500)),
              const SizedBox(height: 6),
              Text('Writing $quantity cards on $topic.\nThis usually takes 10–30 seconds.',
                  textAlign: TextAlign.center, style: tgStyle(14, color: context.tg.sub, height: 1.4)),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: const LinearProgressIndicator(minHeight: 4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
