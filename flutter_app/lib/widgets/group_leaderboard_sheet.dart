import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../services/api_service.dart';
import 'pro_widgets.dart';
import 'tg_widgets.dart';

/// This week's group leaderboard (quiz answers, check-ins, flashcards) with a Pro "Start quiz battle" action.
/// Returns true when a battle was started (so the chat can refresh).
Future<bool> showGroupLeaderboard(BuildContext context, {required int groupId, required String groupName}) async {
  final started = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LeaderboardSheet(groupId: groupId, groupName: groupName),
  );
  return started == true;
}

class _LeaderboardSheet extends StatefulWidget {
  final int groupId;
  final String groupName;
  const _LeaderboardSheet({required this.groupId, required this.groupName});

  @override
  State<_LeaderboardSheet> createState() => _LeaderboardSheetState();
}

class _LeaderboardSheetState extends State<_LeaderboardSheet> {
  Map<String, dynamic>? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<ApiService>().get('/groups/leaderboard', params: {'group_id': widget.groupId});
      if (mounted) setState(() => _d = Map<String, dynamic>.from(res.data['data'] as Map));
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  Future<void> _battle() async {
    if (!isProUser) {
      await showProSheet(context,
          reason: 'Quiz battles post 5–10 AI questions to the group. Every correct answer scores 10 points on the weekly leaderboard.');
      return;
    }
    final topic = TextEditingController();
    var count = 5;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Start a quiz battle'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: topic,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Topic', hintText: 'e.g. Operating Systems'),
            ),
            const SizedBox(height: 14),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 5, label: Text('5 questions')),
                ButtonSegment(value: 10, label: Text('10 questions')),
              ],
              selected: {count},
              onSelectionChanged: (s) => setD(() => count = s.first),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start')),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    showTgSnack(context, 'Writing $count questions…');
    try {
      await context.read<ApiService>().post('/groups/battle', {
        'group_id': widget.groupId,
        'topic': topic.text.trim(),
        'count': count,
      });
      if (!mounted) return;
      showTgSnack(context, 'Quiz battle started! ⚔️');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted && !await handleProError(context, e) && mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final rows = (_d?['leaderboard'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const TgSheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Row(children: [
                const Icon(Icons.emoji_events_rounded, color: kProGold, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Weekly leaderboard', style: tgStyle(18, w: FontWeight.w800, color: c.text)),
                    Text(
                      '${widget.groupName}${_d != null ? ' · ${_d!['battles']} battle${_d!['battles'] == 1 ? '' : 's'} this week' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tgStyle(12.5, color: c.sub),
                    ),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
              child: Text('10 pts per correct quiz answer · 5 per check-in · 1 per 5 flashcards known. Resets Monday.',
                  style: tgStyle(11.5, color: c.hint)),
            ),
            Flexible(
              child: _d == null
                  ? Padding(
                      padding: const EdgeInsets.all(32),
                      child: _error != null
                          ? Text(_error!, style: tgStyle(14, color: kDanger))
                          : const CircularProgressIndicator(),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final r = rows[i];
                        final rank = (r['rank'] as num).toInt();
                        final medal = switch (rank) { 1 => '🥇', 2 => '🥈', 3 => '🥉', _ => null };
                        final me = r['is_me'] == true;
                        return Container(
                          color: me ? kPrimary.withValues(alpha: 0.06) : null,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Row(children: [
                            SizedBox(
                              width: 34,
                              child: Text(medal ?? '$rank',
                                  textAlign: TextAlign.center,
                                  style: tgStyle(medal != null ? 20 : 15, w: FontWeight.w700, color: c.sub)),
                            ),
                            const SizedBox(width: 6),
                            TgAvatar(name: '${r['name']}', imageUrl: r['avatar_url'] as String?, size: 38),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Flexible(
                                    child: Text(me ? 'You' : '${r['name']}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tgStyle(14.5, w: FontWeight.w600, color: c.text)),
                                  ),
                                  if (r['is_pro'] == true) ...[const SizedBox(width: 5), const ProBadge(size: 8.5)],
                                ]),
                                Text(
                                  '${r['quiz_correct']}/${r['quiz_answered']} quiz · ${r['checkins']} check-ins · ${r['cards_known']} cards',
                                  style: tgStyle(11.5, color: c.sub),
                                ),
                              ]),
                            ),
                            Text('${r['points']}', style: tgStyle(17, w: FontWeight.w800, color: kPrimary)),
                            Text(' pts', style: tgStyle(11.5, color: c.sub)),
                          ]),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _battle,
                  icon: const Text('⚔️', style: TextStyle(fontSize: 17)),
                  label: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Start a quiz battle'),
                    if (!isProUser) ...[const SizedBox(width: 8), const ProBadge(size: 9)],
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
