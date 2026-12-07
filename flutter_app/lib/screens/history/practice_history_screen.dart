import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/deck_model.dart';
import '../../models/history_model.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';
import '../decks/practice_screen.dart';

/// Practice history for all decks, or a single deck when [deck] is given.
class PracticeHistoryScreen extends StatefulWidget {
  final DeckModel? deck;
  const PracticeHistoryScreen({super.key, this.deck});

  @override
  State<PracticeHistoryScreen> createState() => _PracticeHistoryScreenState();
}

class _PracticeHistoryScreenState extends State<PracticeHistoryScreen> {
  List<PracticeSession> _sessions = [];
  PracticeSummary _summary = const PracticeSummary();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<ApiService>().get('/practice/history',
          params: widget.deck != null ? {'deck_id': widget.deck!.id} : null);
      final data = res.data['data'] as Map;
      if (!mounted) return;
      setState(() {
        _sessions = (data['sessions'] as List)
            .map((j) => PracticeSession.fromJson(Map<String, dynamic>.from(j as Map)))
            .toList();
        _summary = PracticeSummary.fromJson(Map<String, dynamic>.from(data['summary'] as Map));
        _error = null;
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

  void _open(PracticeSession s) {
    final deck = s.deck ?? widget.deck;
    if (deck == null) {
      showTgSnack(context, 'This deck no longer exists');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PracticeScreen(deck: deck, canEdit: deck.userId == ApiService.currentUid)),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tg.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Practice history', style: tgStyle(18, w: FontWeight.w500, color: Colors.white)),
            if (widget.deck != null)
              Text(widget.deck!.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tgStyle(13, color: Colors.white.withValues(alpha: 0.75))),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(color: kPrimary, onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load history",
          message: _error,
          actionLabel: 'Try again',
          onAction: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    if (_sessions.isEmpty) {
      return const TgScrollFill(
        child: TgEmptyState(
          icon: Icons.history,
          title: 'No practice yet',
          message: 'Finish a practice round and your score, time and progress will be saved here.',
        ),
      );
    }

    final streak = dayStreak(_sessions.map((s) => s.createdAt));
    final children = <Widget>[
      FadeSlideIn(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            children: [
              _Stat(value: '${_summary.sessions}', label: 'Sessions', icon: Icons.replay, color: kPrimary),
              const SizedBox(width: 8),
              _Stat(value: '${_summary.cards}', label: 'Cards', icon: Icons.style_outlined, color: const Color(0xFF665FFF)),
              const SizedBox(width: 8),
              _Stat(value: '${_summary.accuracy}%', label: 'Accuracy', icon: Icons.track_changes, color: kSuccess),
              const SizedBox(width: 8),
              _Stat(value: '$streak', label: streak == 1 ? 'Day streak' : 'Days streak',
                  icon: Icons.local_fire_department, color: kWarning),
            ],
          ),
        ),
      ),
      FadeSlideIn(
        delay: const Duration(milliseconds: 80),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(color: context.tg.surface, borderRadius: BorderRadius.circular(14)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Last 7 days', style: tgStyle(15, w: FontWeight.w500)),
                  const Spacer(),
                  Text('Total time ${formatDuration(_summary.seconds)}', style: tgStyle(13, color: context.tg.sub)),
                ],
              ),
              const SizedBox(height: 12),
              _WeekChart(counts: cardsPerDay(_sessions)),
            ],
          ),
        ),
      ),
    ];

    String? lastDay;
    for (var i = 0; i < _sessions.length; i++) {
      final s = _sessions[i];
      final day = formatDay(s.createdAt);
      if (day != lastDay) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
          child: Text(day, style: tgStyle(14, w: FontWeight.w500, color: kPrimary)),
        ));
        lastDay = day;
      }
      final next = i + 1 < _sessions.length ? _sessions[i + 1] : null;
      children.add(FadeSlideIn(
        key: ValueKey('s-${s.id}'),
        delay: Duration(milliseconds: 25 * (i < 12 ? i : 12)),
        child: _SessionRow(
          session: s,
          showDeck: widget.deck == null,
          showDivider: next != null && formatDay(next.createdAt) == day,
          onTap: () => _open(s),
        ),
      ));
    }
    children.add(const SizedBox(height: 24));
    return ListView(physics: const AlwaysScrollableScrollPhysics(), children: children);
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  const _Stat({required this.value, required this.label, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 4),
            Text(value, style: tgStyle(17, w: FontWeight.w600)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(11.5, color: c.sub)),
          ],
        ),
      ),
    );
  }
}

class _WeekChart extends StatelessWidget {
  final List<int> counts;
  const _WeekChart({required this.counts});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final maxCount = counts.fold<int>(0, (m, v) => v > m ? v : m);
    final today = DateTime.now();
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return SizedBox(
      height: 110,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < counts.length; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(counts[i] > 0 ? '${counts[i]}' : '', style: tgStyle(11, color: c.sub)),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: maxCount == 0 ? 0 : counts[i] / maxCount),
                    duration: Duration(milliseconds: 500 + i * 60),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => Container(
                      width: 22,
                      height: 4 + 64 * v,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: counts[i] == 0
                            ? c.divider
                            : (i == counts.length - 1 ? kPrimary : kPrimary.withValues(alpha: 0.45)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    labels[today.subtract(Duration(days: counts.length - 1 - i)).weekday - 1],
                    style: tgStyle(12,
                        w: i == counts.length - 1 ? FontWeight.w600 : FontWeight.w400,
                        color: i == counts.length - 1 ? kPrimary : c.sub),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  final PracticeSession session;
  final bool showDeck;
  final bool showDivider;
  final VoidCallback onTap;

  const _SessionRow({required this.session, required this.showDeck, required this.showDivider, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final s = session;
    final color = s.percent >= 70 ? kSuccess : (s.percent >= 50 ? kWarning : kDanger);
    final deckTitle = s.deck?.title ?? 'Deleted deck';
    return Material(
      color: c.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Row(
            children: [
              SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: s.total == 0 ? 0 : s.known / s.total,
                      strokeWidth: 4,
                      backgroundColor: c.divider,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                    Center(child: Text('${s.percent}', style: tgStyle(13, w: FontWeight.w600, color: color))),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(0, 12, 14, 12),
                  decoration: BoxDecoration(
                    border: showDivider ? Border(bottom: BorderSide(color: c.divider, width: 0.7)) : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(showDeck ? deckTitle : '${s.known} of ${s.total} known',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tgStyle(15.5, w: FontWeight.w500)),
                                ),
                                if (s.reviewRound) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: kWarning.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text('Review', style: tgStyle(11, w: FontWeight.w600, color: kWarning)),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (showDeck) '${s.known}/${s.total} known',
                                formatDuration(s.durationSec),
                              ].join(' · '),
                              style: tgStyle(13.5, color: c.sub),
                            ),
                          ],
                        ),
                      ),
                      Text(formatTime(s.createdAt), style: tgStyle(13, color: c.sub)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
