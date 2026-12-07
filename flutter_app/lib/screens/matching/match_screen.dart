import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../widgets/animations.dart';
import '../../widgets/tg_widgets.dart';
import 'direct_chat_screen.dart';

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

typedef _PartnerSuggestion = ({
  UserModel user,
  int score,
  bool sameField,
  String matchStatus,
  String matchDirection,
});

typedef _DmThread = ({UserModel user, String lastMessage, DateTime lastAt, bool lastFromMe});

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key});

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  final _chat = ChatService();
  List<_PartnerSuggestion> _matches = [];
  List<_DmThread> _threads = [];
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
    final api = context.read<ApiService>();
    try {
      final results = await Future.wait([
        api.get('/match/suggest'),
        _chat.fetchDmThreads(api).catchError((_) => <_DmThread>[]),
      ]);
      final res = results[0] as dynamic;
      final threads = results[1] as List<_DmThread>;
      if (!mounted) return;

      final loaded = (res.data['data'] as List).map<_PartnerSuggestion>((j) {
        final user = UserModel.fromJson(Map<String, dynamic>.from(j['user'] as Map));
        return (
          user: user,
          score: (j['score'] as num).toInt(),
          sameField: j['same_field'] == true,
          matchStatus: (j['match_status'] ?? '').toString(),
          matchDirection: (j['match_direction'] ?? '').toString(),
        );
      }).toList();

      setState(() {
        _matches = loaded;
        _threads = threads;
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

  void _updateStatus(String userId, String status, {String direction = 'outgoing'}) {
    setState(() {
      _matches = _matches.map((m) {
        if (m.user.id != userId) return m;
        return (
          user: m.user,
          score: m.score,
          sameField: m.sameField,
          matchStatus: status,
          matchDirection: direction,
        );
      }).toList();
    });
  }

  Future<void> _connect(UserModel user) async {
    setState(() => _sending.add(user.id));
    try {
      final res = await context.read<ApiService>().post('/match/request', {'matched_user_id': user.id});
      if (!mounted) return;
      final data = res.data['data'];
      final nextStatus = data is Map ? (data['status'] ?? 'pending').toString() : 'pending';
      _updateStatus(user.id, nextStatus, direction: 'outgoing');
      final name = user.name.isNotEmpty ? user.name : 'this student';
      showTgSnack(
        context,
        nextStatus == 'accepted' ? 'Connected with $name!' : 'Request sent to $name',
      );
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _sending.remove(user.id));
    }
  }

  Future<void> _respond(UserModel user, String action) async {
    setState(() => _sending.add(user.id));
    try {
      final status = await _chat.respondToMatch(
        context.read<ApiService>(),
        userId: user.id,
        action: action,
      );
      if (!mounted) return;
      if (status == 'rejected') {
        setState(() {
          _matches = _matches.where((m) => m.user.id != user.id).toList();
        });
        showTgSnack(context, 'Request declined');
      } else {
        _updateStatus(user.id, status, direction: 'incoming');
        showTgSnack(context, 'Connected with ${user.name.isNotEmpty ? user.name : 'student'}!');
      }
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _sending.remove(user.id));
    }
  }

  void _openDm(UserModel peer) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DirectChatScreen(peer: peer)),
    ).then((_) => _load());
  }

  String _details(UserModel u) => [
        u.exam,
        if ((u.city ?? '').isNotEmpty) u.city!,
        _cap(u.level),
      ].where((p) => p.isNotEmpty).join(' · ');

  Color _scoreColor(BuildContext context, int s) => s >= 70 ? kSuccess : (s >= 50 ? kWarning : context.tg.sub);

  void _showProfile(_PartnerSuggestion item) {
    final u = item.user;
    final score = item.score;
    final isIncoming = item.matchStatus == 'pending' && item.matchDirection == 'incoming';
    final isSent = item.matchStatus == 'pending' && item.matchDirection != 'incoming';
    final isConnected = item.matchStatus == 'accepted';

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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openDm(u);
                        },
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: const Text('Message'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: (isSent || isConnected)
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                if (isIncoming) {
                                  _respond(u, 'accept');
                                } else {
                                  _connect(u);
                                }
                              },
                        child: Text(
                          isConnected
                              ? 'Connected'
                              : (isIncoming ? 'Accept' : (isSent ? 'Request sent' : 'Connect')),
                        ),
                      ),
                    ),
                  ],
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
    if (_matches.isEmpty && _threads.isEmpty) {
      return const TgScrollFill(
        child: TgEmptyState(
          icon: Icons.people_alt_outlined,
          title: 'No partners yet',
          message: "We'll suggest students as soon as they join. Pull down to refresh.",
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

    final incoming = items.where((m) => m.matchStatus == 'pending' && m.matchDirection == 'incoming').toList();
    final rest = items.where((m) => !(m.matchStatus == 'pending' && m.matchDirection == 'incoming')).toList();
    final sameFieldItems = rest.where((m) => m.sameField).toList();
    final otherItems = rest.where((m) => !m.sameField).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (_query.isEmpty && _threads.isNotEmpty) ...[
          const TgSectionHeader('Direct messages'),
          for (var i = 0; i < _threads.length; i++)
            _dmRow(_threads[i], i == _threads.length - 1),
        ],
        if (incoming.isNotEmpty) ...[
          const TgSectionHeader('Connection requests'),
          for (var i = 0; i < incoming.length; i++)
            _row(incoming[i], i == incoming.length - 1),
        ],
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
              child: _row(sameFieldItems[i], i == sameFieldItems.length - 1),
            ),
          if (otherItems.isNotEmpty) ...[
            const TgSectionHeader('Other study partners'),
            for (var i = 0; i < otherItems.length; i++)
              FadeSlideIn(
                delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
                child: _row(otherItems[i], i == otherItems.length - 1),
              ),
          ],
        ] else if (otherItems.isNotEmpty) ...[
          const TgSectionHeader('Study partners'),
          for (var i = 0; i < otherItems.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
              child: _row(otherItems[i], i == otherItems.length - 1),
            ),
        ],
        const TgFootnote(
          'Same-field partners appear first. Tap Message on any aspirant to chat directly.',
        ),
      ],
    );
  }

  Widget _dmRow(_DmThread t, bool last) {
    final u = t.user;
    final prefix = t.lastFromMe ? 'You: ' : '';
    return TgListRow(
      leading: TgAvatar(name: u.name.isNotEmpty ? u.name : '?', imageUrl: u.avatarUrl),
      title: u.name.isNotEmpty ? u.name : 'Student',
      meta: u.exam,
      subtitle: '$prefix${t.lastMessage}',
      showDivider: !last,
      onTap: () => _openDm(u),
      trailingCenter: Icon(Icons.chevron_right, color: context.tg.hint, size: 20),
    );
  }

  Widget _row(_PartnerSuggestion item, bool last) {
    final u = item.user;
    final score = item.score;
    final isIncoming = item.matchStatus == 'pending' && item.matchDirection == 'incoming';
    final isSent = item.matchStatus == 'pending' && item.matchDirection != 'incoming';
    final isConnected = item.matchStatus == 'accepted';
    final sending = _sending.contains(u.id);

    return TgListRow(
      leading: TgAvatar(name: u.name.isNotEmpty ? u.name : '?', imageUrl: u.avatarUrl),
      title: u.name.isNotEmpty ? u.name : 'Student',
      meta: '$score%',
      metaColor: _scoreColor(context, score),
      subtitle: _details(u),
      showDivider: !last,
      onTap: () => _showProfile(item),
      trailingCenter: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline, size: 20, color: kPrimary),
            tooltip: 'Message',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () => _openDm(u),
          ),
          if (isConnected)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text('Connected', style: tgStyle(13.5, w: FontWeight.w500, color: kSuccess)),
            )
          else if (isSent)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text('Sent', style: tgStyle(13.5, color: context.tg.sub)),
            )
          else if (isIncoming) ...[
            SizedBox(
              height: 32,
              child: FilledButton(
                onPressed: sending ? null : () => _respond(u, 'accept'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                  textStyle: tgStyle(13.5, w: FontWeight.w500),
                ),
                child: sending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Accept'),
              ),
            ),
            IconButton(
              icon: Icon(Icons.close, size: 18, color: context.tg.sub),
              tooltip: 'Decline',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: sending ? null : () => _respond(u, 'decline'),
            ),
          ] else
            SizedBox(
              height: 32,
              child: FilledButton(
                onPressed: sending ? null : () => _connect(u),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: const StadiumBorder(),
                  textStyle: tgStyle(13.5, w: FontWeight.w500),
                ),
                child: sending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Connect'),
              ),
            ),
        ],
      ),
    );
  }
}
