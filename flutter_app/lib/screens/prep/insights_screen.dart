import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'mock_screens.dart';
import 'study_plan_screen.dart';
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
    explorePrepTool('insights');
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

