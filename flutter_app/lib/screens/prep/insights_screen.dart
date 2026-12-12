import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/chat_widgets.dart' show formatDay;
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'mock_screens.dart';
import 'prep_widgets.dart';

/// Weak-topic report built from mock tests and flashcard practice (last 60 days).
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  Map<String, dynamic>? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<ApiService>().get('/insights/report');
      if (mounted) {
        setState(() {
        _d = Map<String, dynamic>.from(res.data['data'] as Map);
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  List<Map<String, dynamic>> _list(String k) =>
      (_d?[k] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: const Text('Weak topics')),
      body: d == null
          ? (_error != null
              ? TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load", message: _error,
                  actionLabel: 'Try again', onAction: _load)
              : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(0, 12, 0, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  PrepCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Last 60 days', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
                      const SizedBox(height: 10),
                      Row(children: [
                        StatTile('${d['totals']['mock_tests']}', 'Mock tests'),
                        const SizedBox(width: 8),
                        StatTile('${d['totals']['mock_questions']}', 'Questions'),
                        const SizedBox(width: 8),
                        StatTile('${d['totals']['practice_sessions']}', 'Practice'),
                        const SizedBox(width: 8),
                        StatTile('${d['totals']['cards_reviewed']}', 'Cards'),
                      ]),
                    ]),
                  ),
                  if (d['has_data'] != true)
                    PrepCard(
                      child: Column(children: [
                        const Icon(Icons.query_stats_rounded, size: 40, color: kPrimary),
                        const SizedBox(height: 8),
                        Text('Not enough data yet', style: tgStyle(16, w: FontWeight.w700, color: c.text)),
                        const SizedBox(height: 4),
                        Text('Take a mock test or practise a few decks. Your weak topics will show up here.',
                            textAlign: TextAlign.center, style: tgStyle(13.5, color: c.sub, height: 1.4)),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => const MockHomeScreen()))
                              .then((_) => _load()),
                          icon: const Icon(Icons.timer_outlined),
                          label: const Text('Take a mock test'),
                        ),
                      ]),
                    )
                  else ...[
                    PrepCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.trending_down_rounded, color: kDanger),
                          const SizedBox(width: 8),
                          Text('Weakest topics', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                        ]),
                        const SizedBox(height: 12),
                        if (_list('weak').isEmpty)
                          Text('No weak topics right now. Great work! 💪', style: tgStyle(13.5, color: c.sub)),
                        for (final t in _list('weak')) _bar(t),
                      ]),
                    ),
                    if ((d['locked_count'] as num? ?? 0) > 0)
                      ProUpsellCard(
                        title: '${d['locked_count']} more topics in your report',
                        body: 'Pro shows accuracy for every topic you practise, plus a weekly AI study plan built around them.',
                        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      ),
                    if (_list('strong').isNotEmpty)
                      PrepCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(Icons.trending_up_rounded, color: kSuccess),
                            const SizedBox(width: 8),
                            Text('Strong topics', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                          ]),
                          const SizedBox(height: 12),
                          for (final t in _list('strong')) _bar(t),
                        ]),
                      ),
                  ],
                  PrepCard(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StudyPlanScreen())),
                    child: Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFA78BFA), Color(0xFF7C3AED)]),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(Icons.event_note_outlined, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text('My study plan', style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                            const SizedBox(width: 8),
                            const ProBadge(),
                          ]),
                          Text('A 7-day AI plan built on these topics', style: tgStyle(12.5, color: c.sub)),
                        ]),
                      ),
                      Icon(Icons.chevron_right, color: c.hint),
                    ]),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _bar(Map<String, dynamic> t) {
    final sources = (t['sources'] as List? ?? []).join(' + ');
    return AccuracyBar(
      label: '${t['topic']}',
      accuracy: (t['accuracy'] as num).toInt(),
      detail: '${t['correct']}/${t['attempted']} correct · from $sources',
    );
  }
}

/// Weekly AI study plan (Pro). Regenerates itself every 7 days, adapting to how much was completed.
class StudyPlanScreen extends StatefulWidget {
  const StudyPlanScreen({super.key});

  @override
  State<StudyPlanScreen> createState() => _StudyPlanScreenState();
}

class _StudyPlanScreenState extends State<StudyPlanScreen> {
  Map<String, dynamic>? _p;
  String? _error;
  bool _needsPro = false;
  bool _busy = false;
  final Set<String> _done = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _apply(Map<String, dynamic> p) {
    _p = p;
    _done
      ..clear()
      ..addAll((p['done'] as List? ?? []).map((e) => '$e'));
  }

  Future<void> _load({bool regenerate = false}) async {
    final api = context.read<ApiService>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = regenerate
          ? await api.post('/insights/plan', {'regenerate': true})
          : await api.get('/insights/plan');
      if (mounted) setState(() => _apply(Map<String, dynamic>.from(res.data['data'] as Map)));
    } catch (e) {
      if (!mounted) return;
      if (isProRequiredError(e)) {
        setState(() => _needsPro = true);
      } else if (_p != null) {
        showTgSnack(context, apiErrorMessage(e));
      } else {
        setState(() => _error = apiErrorMessage(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(String key, bool done) async {
    setState(() => done ? _done.add(key) : _done.remove(key));
    try {
      final res = await context.read<ApiService>().post('/insights/plan', {
        'plan_id': _p!['id'],
        'key': key,
        'done': done,
      });
      if (mounted) setState(() => _p!['progress'] = res.data['data']['progress']);
    } catch (e) {
      if (!mounted) return;
      setState(() => done ? _done.remove(key) : _done.add(key));
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  static IconData _typeIcon(String t) => switch (t) {
        'practice' => Icons.style_outlined,
        'pyq' => Icons.history_edu_outlined,
        'mock' => Icons.timer_outlined,
        'learn' => Icons.lightbulb_outline,
        _ => Icons.menu_book_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Study plan'),
        actions: [
          if (_p != null)
            IconButton(
              tooltip: 'Rebuild plan',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _busy
                  ? null
                  : () async {
                      final ok = await confirmTg(context,
                          title: 'Rebuild your plan?',
                          message: 'A fresh 7-day plan is made from your latest results. You can do this once a day.',
                          confirmLabel: 'Rebuild');
                      if (ok) _load(regenerate: true);
                    },
            ),
        ],
      ),
      body: _needsPro
          ? TgEmptyState(
              icon: Icons.event_note_outlined,
              color: const Color(0xFF7C3AED),
              title: 'Your personal study plan',
              message: 'Pro builds a 7-day plan around your weakest topics and study hours, and adapts it every week.',
              actionLabel: 'See Pro plans',
              onAction: () async {
                if (await showProSheet(context) && mounted) {
                  setState(() => _needsPro = false);
                  _load();
                }
              },
            )
          : _p == null
              ? (_error != null
                  ? TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load plan", message: _error,
                      actionLabel: 'Try again', onAction: _load)
                  : Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 14),
                        Text('Building your plan…', style: tgStyle(14, color: c.sub)),
                      ]),
                    ))
              : _plan(_p!),
    );
  }

  Widget _plan(Map<String, dynamic> p) {
    final c = context.tg;
    final days = (p['days'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final focus = (p['focus'] as List? ?? []).map((e) => '$e').toList();
    final progress = (p['progress'] as num?)?.toInt() ?? 0;
    final renews = DateTime.tryParse('${p['renews_at']}')?.toLocal();
    return ListView(
      padding: EdgeInsets.fromLTRB(0, 12, 0, 24 + MediaQuery.paddingOf(context).bottom),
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
            if ('${p['summary']}'.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('${p['summary']}', style: tgStyle(13.5, color: c.text, height: 1.4)),
            ],
            if (focus.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final f in focus)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(f, style: tgStyle(12, w: FontWeight.w600, color: const Color(0xFF7C3AED))),
                  ),
              ]),
            ],
            if (renews != null) ...[
              const SizedBox(height: 10),
              Text('A new plan is made on ${formatDay(renews)}, adjusted to how much you finish.',
                  style: tgStyle(12, color: c.hint)),
            ],
          ]),
        ),
        for (var d = 0; d < days.length; d++)
          PrepCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('${days[d]['day']}', style: tgStyle(15, w: FontWeight.w800, color: c.text)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${days[d]['focus']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: tgStyle(13.5, w: FontWeight.w600, color: kPrimary)),
                ),
              ]),
              for (var t = 0; t < (days[d]['tasks'] as List).length; t++)
                Builder(builder: (_) {
                  final task = Map<String, dynamic>.from((days[d]['tasks'] as List)[t] as Map);
                  final key = '$d.$t';
                  final done = _done.contains(key);
                  return CheckboxListTile(
                    value: done,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.trailing,
                    onChanged: (v) => _toggle(key, v ?? false),
                    secondary: Icon(_typeIcon('${task['type']}'), color: done ? c.hint : kPrimary, size: 22),
                    title: Text('${task['title']}',
                        style: tgStyle(14, color: done ? c.hint : c.text).copyWith(
                            decoration: done ? TextDecoration.lineThrough : null)),
                    subtitle: Text('${task['minutes']} min', style: tgStyle(12, color: c.sub)),
                  );
                }),
            ]),
          ),
      ],
    );
  }
}
