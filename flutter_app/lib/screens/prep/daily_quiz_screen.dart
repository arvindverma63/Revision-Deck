import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import 'prep_widgets.dart';

/// Daily current-affairs quiz for UPSC / SSC, built each morning from the day's national news.
class DailyQuizScreen extends StatefulWidget {
  /// 'upsc' or 'ssc'; defaults to UPSC.
  final String? initialExam;
  const DailyQuizScreen({super.key, this.initialExam});

  @override
  State<DailyQuizScreen> createState() => _DailyQuizScreenState();
}

class _DailyQuizScreenState extends State<DailyQuizScreen> {
  late String _exam = widget.initialExam == 'ssc' ? 'ssc' : 'upsc';
  Map<String, dynamic>? _d;
  String? _error;
  bool _loading = true;
  final Map<String, Map<int, int>> _picked = {'upsc': {}, 'ssc': {}};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ApiService>().get('/quiz/daily', params: {'exam': _exam});
      if (mounted) setState(() => _d = Map<String, dynamic>.from(res.data['data'] as Map));
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final qs = (_d?['questions'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final picked = _picked[_exam]!;
    final correct = picked.entries.where((e) => e.key < qs.length && qs[e.key]['correct_option'] == e.value).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Daily current affairs')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'upsc', label: Text('UPSC'), icon: Icon(Icons.account_balance_outlined)),
                ButtonSegment(value: 'ssc', label: Text('SSC'), icon: Icon(Icons.badge_outlined)),
              ],
              selected: {_exam},
              onSelectionChanged: (s) {
                setState(() => _exam = s.first);
                _load();
              },
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    Text("Loading today's quiz…", style: tgStyle(14, color: c.sub)),
                  ]),
                )
              : _error != null
                  ? TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load the quiz", message: _error,
                      actionLabel: 'Try again', onAction: _load)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(0, 8, 0, 24 + MediaQuery.paddingOf(context).bottom),
                        children: [
                          PrepCard(
                            child: Row(children: [
                              const Icon(Icons.newspaper_outlined, color: kSuccess, size: 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text("Today's quiz · ${_d?['date'] ?? ''}",
                                      style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                                  Text(
                                    _d?['source'] == 'gk'
                                        ? 'News was unavailable, so today is general studies.'
                                        : "From the last two days' national news. A new quiz every morning.",
                                    style: tgStyle(12.5, color: c.sub),
                                  ),
                                ]),
                              ),
                              Column(children: [
                                Text('$correct/${picked.length}', style: tgStyle(18, w: FontWeight.w800, color: kSuccess)),
                                Text('correct', style: tgStyle(11, color: c.sub)),
                              ]),
                            ]),
                          ),
                          for (var i = 0; i < qs.length; i++) _question(i, qs[i]),
                          if ((_d?['locked_count'] as num? ?? 0) > 0)
                            ProUpsellCard(
                              title: '${_d!['locked_count']} more questions today',
                              body: 'Pro unlocks the full daily current-affairs quiz with explanations.',
                              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            ),
                        ],
                      ),
                    ),
        ),
      ]),
    );
  }

  Widget _question(int i, Map<String, dynamic> q) {
    final c = context.tg;
    final options = (q['options'] as List).map((e) => '$e').toList();
    final correct = (q['correct_option'] as num).toInt();
    final choice = _picked[_exam]![i];
    final answered = choice != null;
    return PrepCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Q${i + 1}', style: tgStyle(13, w: FontWeight.w800, color: c.sub)),
          const SizedBox(width: 8),
          if ('${q['topic'] ?? ''}'.isNotEmpty)
            Flexible(
              child: Text('${q['topic']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: tgStyle(12, w: FontWeight.w600, color: kPrimary)),
            ),
        ]),
        const SizedBox(height: 6),
        Text('${q['question']}', style: tgStyle(15.5, w: FontWeight.w600, color: c.text, height: 1.4)),
        const SizedBox(height: 10),
        for (var o = 0; o < options.length; o++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: !answered
                  ? c.bg
                  : (o == correct
                      ? kSuccess.withValues(alpha: 0.12)
                      : (o == choice ? kDanger.withValues(alpha: 0.1) : c.bg)),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: answered ? null : () => setState(() => _picked[_exam]![i] = o),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(children: [
                    Expanded(child: Text(options[o], style: tgStyle(14.5, color: c.text, height: 1.3))),
                    if (answered && o == correct) const Icon(Icons.check_circle, color: kSuccess, size: 20),
                    if (answered && o == choice && o != correct) const Icon(Icons.cancel, color: kDanger, size: 20),
                  ]),
                ),
              ),
            ),
          ),
        if (answered && '${q['explanation'] ?? ''}'.isNotEmpty)
          Text('💡 ${q['explanation']}', style: tgStyle(13.5, color: c.sub, height: 1.4)),
      ]),
    );
  }
}
