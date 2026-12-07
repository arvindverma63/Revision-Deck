import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/aspirant_profile.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';

class AspirantProfileScreen extends StatefulWidget {
  const AspirantProfileScreen({super.key});

  @override
  State<AspirantProfileScreen> createState() => _AspirantProfileScreenState();
}

class _AspirantProfileScreenState extends State<AspirantProfileScreen> {
  AspirantProfile _p = AspirantProfile();
  final _goal = TextEditingController();
  String _exam = 'GATE';
  int _year = DateTime.now().year + 1;
  String _origExam = '';
  int? _origYear;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<ApiService>();
    try {
      final results = await Future.wait([api.me(), api.aspirant(refresh: true)]);
      final me = results[0] as Map<String, dynamic>;
      final profile = results[1] as AspirantProfile?;
      if (!mounted) return;
      setState(() {
        final exam = (me['exam'] as String?)?.trim() ?? '';
        _exam = exam.isNotEmpty ? exam : 'GATE';
        _origExam = exam;
        _origYear = me['target_year'] as int?;
        if (_origYear != null) _year = _origYear!;
        _p = profile?.copy() ?? AspirantProfile();
        _goal.text = _p.goal;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = apiErrorMessage(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final api = context.read<ApiService>();
    _p.goal = _goal.text.trim();
    try {
      if (_exam != _origExam || _year != _origYear) {
        await api.post('/users/update', {'exam': _exam, 'target_year': _year});
      }
      await api.saveAspirant(_p);
      if (!mounted) return;
      showTgSnack(context, 'Profile saved. Your AI tutor is now personalised.');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  List<String> get _subjectOptions {
    final base = kExamSubjects[_exam] ?? const <String>[];
    final extra = {..._p.weakSubjects, ..._p.strongSubjects}.where((s) => !base.contains(s));
    return [...base, ...extra];
  }

  void _toggle(String subject, {required bool weak}) {
    setState(() {
      final target = weak ? _p.weakSubjects : _p.strongSubjects;
      final other = weak ? _p.strongSubjects : _p.weakSubjects;
      if (target.contains(subject)) {
        target.remove(subject);
      } else {
        target.add(subject);
        other.remove(subject);
      }
    });
  }

  Future<void> _addSubject({required bool weak}) async {
    final name = await promptTgText(context, title: 'Add subject', hint: 'Subject or topic',
        capitalization: TextCapitalization.words);
    if (name == null || name.isEmpty) return;
    setState(() {
      final target = weak ? _p.weakSubjects : _p.strongSubjects;
      if (!target.contains(name)) target.add(name);
      (weak ? _p.strongSubjects : _p.weakSubjects).remove(name);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tg.bg,
      appBar: AppBar(title: const Text('Aspirant profile')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? TgEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: "Couldn't load your profile",
                  message: _error,
                  actionLabel: 'Try again',
                  onAction: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    _load();
                  },
                )
              : _buildForm(),
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton(
              heroTag: 'fab-aspirant',
              onPressed: _saving ? null : _save,
              tooltip: 'Save',
              child: _saving
                  ? const SizedBox(width: 22, height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Icon(Icons.check),
            ),
    );
  }

  Widget _buildForm() {
    final years = List.generate(4, (i) => DateTime.now().year + i);
    final pct = (_p.completeness * 100).round();
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        FadeSlideIn(
          child: Container(
            color: context.tg.surface,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
            child: Row(
              children: [
                const PopIn(
                  child: TgAvatar(name: 'AI', size: 56, icon: Icons.auto_awesome,
                      colors: [Color(0xFF82B1FF), Color(0xFF665FFF)]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Personalise your AI tutor', style: tgStyle(17, w: FontWeight.w500)),
                      const SizedBox(height: 2),
                      Text('Plans, quizzes and explanations will be tailored to you.',
                          style: tgStyle(14, color: context.tg.sub)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: _p.completeness),
                                duration: const Duration(milliseconds: 500),
                                curve: Curves.easeOutCubic,
                                builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 6),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('$pct%', style: tgStyle(13, w: FontWeight.w500, color: kPrimary)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TgSection(
          header: 'Exam',
          children: [
            TgSettingsRow(
              icon: Icons.school_outlined,
              title: 'Target exam',
              value: _exam,
              onTap: () async {
                final v = await pickExam(context, _exam);
                if (v != null) setState(() => _exam = v);
              },
            ),
            TgSettingsRow(
              icon: Icons.event_outlined,
              title: 'Target year',
              value: '$_year',
              onTap: () async {
                final v = await showTgPicker<int>(context, title: 'Target year', options: years,
                    selected: years.contains(_year) ? _year : years[1]);
                if (v != null) setState(() => _year = v);
              },
            ),
            TgSettingsRow(
              icon: Icons.account_tree_outlined,
              title: 'Branch / stream',
              subtitle: _p.branch.isEmpty ? branchHint(_exam) : null,
              value: _p.branch.isEmpty ? 'Add' : _p.branch,
              showDivider: false,
              onTap: () async {
                final v = await promptTgText(context, title: 'Branch / stream', initial: _p.branch,
                    hint: branchHint(_exam), capitalization: TextCapitalization.words);
                if (v != null) setState(() => _p.branch = v);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        TgSection(
          header: 'Preparation',
          children: [
            TgSettingsRow(
              icon: Icons.repeat,
              title: 'Attempt',
              value: _attemptLabel(_p.attempt),
              onTap: () async {
                final v = await showTgPicker<int>(context, title: 'Which attempt is this?',
                    options: const [1, 2, 3, 4, 5], selected: _p.attempt, labelOf: _attemptLabel);
                if (v != null) setState(() => _p.attempt = v);
              },
            ),
            TgSettingsRow(
              icon: Icons.flag_outlined,
              title: 'Stage',
              value: kPrepStages[_p.prepStage] ?? 'Learning concepts',
              onTap: () async {
                final v = await showTgPicker<String>(context, title: 'Where are you in your preparation?',
                    options: kPrepStages.keys.toList(), selected: _p.prepStage, labelOf: (k) => kPrepStages[k]!);
                if (v != null) setState(() => _p.prepStage = v);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 16, 4),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, color: context.tg.sub),
                  const SizedBox(width: 28),
                  Expanded(child: Text('Daily study time', style: tgStyle(16))),
                  Text('${_fmtHours(_p.dailyHours)} h', style: tgStyle(16, color: kPrimary)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(60, 0, 8, 8),
              child: Slider(
                value: _p.dailyHours.clamp(1, 14),
                min: 1,
                max: 14,
                divisions: 26,
                label: '${_fmtHours(_p.dailyHours)} h',
                onChanged: (v) => setState(() => _p.dailyHours = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _subjectSection(
          header: 'Subjects I find difficult',
          selected: _p.weakSubjects,
          color: kDanger,
          weak: true,
        ),
        const TgFootnote('The tutor slows down and adds extra practice for these.'),
        _subjectSection(
          header: 'Subjects I am confident in',
          selected: _p.strongSubjects,
          color: kSuccess,
          weak: false,
        ),
        const SizedBox(height: 12),
        TgSection(
          header: 'Goal',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: TextField(
                controller: _goal,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                style: tgStyle(16),
                onChanged: (v) => setState(() => _p.goal = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'e.g. AIR under 500, IIT Bombay CSE, clear prelims',
                  counterText: '',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TgSection(
          header: 'AI reply language',
          children: [
            for (final entry in kAiLanguages.entries)
              TgSettingsRow(
                title: entry.value,
                showDivider: entry.key != kAiLanguages.keys.last,
                onTap: () => setState(() => _p.language = entry.key),
                trailing: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _p.language == entry.key
                      ? const Icon(Icons.check_circle, key: ValueKey('on'), color: kPrimary)
                      : Icon(Icons.radio_button_unchecked, key: const ValueKey('off'), color: context.tg.divider),
                ),
              ),
          ],
        ),
        const TgFootnote('Only used to personalise your AI tutor. You can change this any time in Settings.'),
      ],
    );
  }

  Widget _subjectSection({
    required String header,
    required List<String> selected,
    required Color color,
    required bool weak,
  }) {
    return TgSection(
      header: header,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _subjectOptions)
                FilterChip(
                  label: Text(s),
                  selected: selected.contains(s),
                  showCheckmark: false,
                  labelStyle: tgStyle(14,
                      w: selected.contains(s) ? FontWeight.w500 : FontWeight.w400,
                      color: selected.contains(s) ? color : context.tg.text),
                  backgroundColor: context.tg.bg,
                  selectedColor: color.withValues(alpha: 0.14),
                  side: BorderSide(color: selected.contains(s) ? color.withValues(alpha: 0.5) : Colors.transparent),
                  shape: const StadiumBorder(),
                  onSelected: (_) => _toggle(s, weak: weak),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18, color: kPrimary),
                label: const Text('Add'),
                labelStyle: tgStyle(14, w: FontWeight.w500, color: kPrimary),
                backgroundColor: context.tg.surface,
                side: BorderSide(color: context.tg.divider),
                shape: const StadiumBorder(),
                onPressed: () => _addSubject(weak: weak),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _attemptLabel(int a) => switch (a) {
        1 => 'First attempt',
        2 => 'Second attempt',
        3 => 'Third attempt',
        _ => '$a${a == 5 ? '+' : 'th'} attempt',
      };

  static String _fmtHours(double h) => h == h.roundToDouble() ? h.toInt().toString() : h.toStringAsFixed(1);

  @override
  void dispose() {
    _goal.dispose();
    super.dispose();
  }
}
