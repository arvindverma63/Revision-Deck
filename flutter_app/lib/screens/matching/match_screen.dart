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

typedef _PartnerSuggestion = ({UserModel user, int score, bool sameField, String matchStatus});

class _MatchScreenState extends State<MatchScreen> {
  List<_PartnerSuggestion> _matches = [];
  final Set<String> _requested = {};
  final Set<String> _connected = {};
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
      final loaded = (res.data['data'] as List).map<_PartnerSuggestion>((j) {
        final user = UserModel.fromJson(Map<String, dynamic>.from(j['user'] as Map));
        final status = (j['match_status'] ?? '').toString();
        return (
          user: user,
          score: (j['score'] as num).toInt(),
          sameField: j['same_field'] == true,
          matchStatus: status,
        );
      }).toList();
      setState(() {
        _matches = loaded;
        _requested
          ..clear()
          ..addAll(loaded.where((m) => m.matchStatus == 'pending').map((m) => m.user.id));
        _connected
          ..clear()
          ..addAll(loaded.where((m) => m.matchStatus == 'accepted').map((m) => m.user.id));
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
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TgSheetHandle(),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      Center(
                        child: TgAvatar(
                          name: u.name.isNotEmpty ? u.name : '?',
                          size: 80,
                          imageUrl: u.avatarUrl,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        u.name.isNotEmpty ? u.name : 'Student',
                        textAlign: TextAlign.center,
                        style: tgStyle(20, w: FontWeight.w500),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$score% match',
                        textAlign: TextAlign.center,
                        style: tgStyle(14, color: _scoreColor(context, score)),
                      ),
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
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: FilledButton(
                  onPressed: (_requested.contains(u.id) || _connected.contains(u.id))
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _connect(u);
                        },
                  child: Text(_connected.contains(u.id)
                      ? 'Connected'
                      : (_requested.contains(u.id) ? 'Request sent' : 'Connect')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TgSearchAppBar(
        title: 'Study partners',
        hint: 'Search by name, exam or city',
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
                m.user.exam.toLowerCase().contains(_query) ||
                (m.user.city ?? '').toLowerCase().contains(_query))
            .toList();

    final sameFieldItems = items.where((m) => m.sameField).toList();
    final otherItems = items.where((m) => !m.sameField).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (items.isEmpty) ...[
          const TgSectionHeader('Study partners'),
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: TgEmptyState(icon: Icons.search_off, title: 'No results'),
          ),
        ] else if (sameFieldItems.isNotEmpty) ...[
          const TgSectionHeader('Same field · Top matches'),
          for (var i = 0; i < sameFieldItems.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
              child: _row(sameFieldItems[i].user, sameFieldItems[i].score, i == sameFieldItems.length - 1),
            ),
          if (otherItems.isNotEmpty) ...[
            const TgSectionHeader('Other study partners'),
            for (var i = 0; i < otherItems.length; i++)
              FadeSlideIn(
                delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
                child: _row(otherItems[i].user, otherItems[i].score, i == otherItems.length - 1),
              ),
          ],
        ] else ...[
          const TgSectionHeader('Study partners'),
          for (var i = 0; i < otherItems.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
              child: _row(otherItems[i].user, otherItems[i].score, i == otherItems.length - 1),
            ),
        ],
        const TgFootnote('Same-field partners appear first, followed by other aspirants in the community.'),
      ],
    );
  }

  Widget _row(UserModel u, int score, bool last) {
    final requested = _requested.contains(u.id);
    final connected = _connected.contains(u.id);
    final sending = _sending.contains(u.id);
    return TgListRow(
      leading: TgAvatar(name: u.name.isNotEmpty ? u.name : '?', imageUrl: u.avatarUrl),
      title: u.name.isNotEmpty ? u.name : 'Student',
      meta: '$score%',
      metaColor: _scoreColor(context, score),
      subtitle: _details(u),
      showDivider: !last,
      onTap: () => _showProfile(u, score),
      trailingCenter: connected
          ? Text('Connected', style: tgStyle(14, w: FontWeight.w500, color: kSuccess))
          : requested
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
