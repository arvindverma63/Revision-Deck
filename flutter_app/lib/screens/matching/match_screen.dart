import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/user_model.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/animations.dart';

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key});

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  List<({UserModel user, int score})> _matches = [];
  final Set<String> _requested = {};
  final Set<String> _sending = {};
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<ApiService>().get('/match/suggest');
      if (!mounted) return;
      setState(() {
        _matches = (res.data['data'] as List)
            .map((j) => (
                  user: UserModel.fromJson(Map<String, dynamic>.from(j['user'] as Map)),
                  score: (j['score'] as num).toInt(),
                ))
            .toList();
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _connect(UserModel user) async {
    setState(() => _sending.add(user.id));
    try {
      await context.read<ApiService>().post('/match/request', {'matched_user_id': user.id});
      if (!mounted) return;
      setState(() => _requested.add(user.id));
      showTgSnack(context, 'Request sent to ${user.name.isNotEmpty ? user.name : 'this student'}');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _sending.remove(user.id));
    }
  }

  String _details(UserModel u) => [
        u.exam,
        if ((u.city ?? '').isNotEmpty) u.city!,
        _cap(u.level),
      ].where((p) => p.isNotEmpty).join(' · ');

  Color _scoreColor(BuildContext context, int s) => s >= 70 ? kSuccess : (s >= 50 ? kWarning : context.tg.sub);

  void _showProfile(UserModel u, int score) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TgSheetHandle(),
            const SizedBox(height: 8),
            Center(child: TgAvatar(name: u.name.isNotEmpty ? u.name : '?', size: 80, imageUrl: u.avatarUrl)),
            const SizedBox(height: 10),
            Text(u.name.isNotEmpty ? u.name : 'Student',
                textAlign: TextAlign.center, style: tgStyle(20, w: FontWeight.w500)),
            const SizedBox(height: 2),
            Text('$score% match', textAlign: TextAlign.center, style: tgStyle(14, color: _scoreColor(context, score))),
            const SizedBox(height: 12),
            TgSettingsRow(icon: Icons.school_outlined, title: u.exam, subtitle: 'Exam'),
            if (u.targetYear != null)
              TgSettingsRow(icon: Icons.event_outlined, title: '${u.targetYear}', subtitle: 'Target year'),
            if ((u.city ?? '').isNotEmpty)
              TgSettingsRow(icon: Icons.location_on_outlined, title: u.city!, subtitle: 'City'),
            TgSettingsRow(icon: Icons.trending_up, title: _cap(u.level), subtitle: 'Level'),
            if (u.studyTime != null)
              TgSettingsRow(icon: Icons.schedule, title: _cap(u.studyTime!), subtitle: 'Studies in the'),
            if (u.studyStyle != null)
              TgSettingsRow(
                icon: Icons.record_voice_over_outlined,
                title: u.studyStyle == 'silent' ? 'Silent study' : 'Group discussion',
                subtitle: 'Study style',
                showDivider: false,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: FilledButton(
                onPressed: _requested.contains(u.id)
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        _connect(u);
                      },
                child: Text(_requested.contains(u.id) ? 'Request sent' : 'Connect'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TgSearchAppBar(
        title: 'Study partners',
        hint: 'Search by name or city',
        onSearch: (q) => setState(() => _query = q.trim().toLowerCase()),
      ),
      body: _loading
          ? const TgSkeletonList(count: 5)
          : RefreshIndicator(color: kPrimary, onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.person_search_outlined,
          title: "Couldn't load partners",
          message: _error,
          actionLabel: 'Try again',
          onAction: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    if (_matches.isEmpty) {
      return const TgScrollFill(
        child: TgEmptyState(
          icon: Icons.people_alt_outlined,
          title: 'No partners yet',
          message: "We'll suggest students preparing for the same exam as soon as they join. Pull down to refresh.",
        ),
      );
    }
    final items = _query.isEmpty
        ? _matches
        : _matches
            .where((m) =>
                m.user.name.toLowerCase().contains(_query) ||
                (m.user.city ?? '').toLowerCase().contains(_query))
            .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const TgSectionHeader('Suggested for you'),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: TgEmptyState(icon: Icons.search_off, title: 'No results'),
          ),
        for (var i = 0; i < items.length; i++)
          FadeSlideIn(
            delay: Duration(milliseconds: 50 * (i < 8 ? i : 8)),
            child: _row(items[i].user, items[i].score, i == items.length - 1),
          ),
        const TgFootnote('Matches are based on your exam, city, target year, level and study habits.'),
      ],
    );
  }

  Widget _row(UserModel u, int score, bool last) {
    final requested = _requested.contains(u.id);
    final sending = _sending.contains(u.id);
    return TgListRow(
      leading: TgAvatar(name: u.name.isNotEmpty ? u.name : '?', imageUrl: u.avatarUrl),
      title: u.name.isNotEmpty ? u.name : 'Student',
      meta: '$score%',
      metaColor: _scoreColor(context, score),
      subtitle: _details(u),
      showDivider: !last,
      onTap: () => _showProfile(u, score),
      trailingCenter: requested
          ? Text('Sent', style: tgStyle(14, color: context.tg.sub))
          : SizedBox(
              height: 32,
              child: FilledButton(
                onPressed: sending ? null : () => _connect(u),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: const StadiumBorder(),
                  textStyle: tgStyle(14, w: FontWeight.w500),
                ),
                child: sending
                    ? const SizedBox(width: 14, height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Connect'),
              ),
            ),
    );
  }
}
