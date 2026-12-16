import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/schedule_model.dart';
import '../../services/api_service.dart';
import '../../services/notification_service.dart';
import '../../services/chat_service.dart';
import '../../widgets/user_profile_sheet.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';
import '../ai/deck_builder_screen.dart';
import '../decks/practice_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = [];
  bool _loading = true;
  bool _checking = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _checkForNewDecks();
  }

  Future<void> _checkForNewDecks() async {
    final generated = await NotificationService.instance.runDueAndRefresh(context.read<ApiService>());
    if (!mounted) return;
    setState(() => _checking = false);
    if (generated > 0) {
      ApiService.decksChanged.value++;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      await loadWithCache(
        context.read<ApiService>(),
        showCached: () => mounted && _loading,
        load: (a) => a.get('/notifications/list'),
        apply: (res, fromCache) {
          if (!mounted) return;
          final data = res.data['data'] as Map;
          setState(() {
            _items = (data['items'] as List)
                .map((j) => AppNotification.fromJson(Map<String, dynamic>.from(j as Map)))
                .toList();
            _error = null;
            _loading = false;
          });
          if (!fromCache) NotificationService.instance.unread.value = (data['unread'] as num?)?.toInt() ?? 0;
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _markRead(AppNotification n) async {
    if (n.isRead) return;
    setState(() => _items = [for (final x in _items) x.id == n.id ? x.markRead() : x]);
    final svc = NotificationService.instance;
    svc.unread.value = (svc.unread.value - 1).clamp(0, 999);
    try {
      await context.read<ApiService>().post('/notifications/read', {'id': n.id});
    } catch (_) {}
  }

  Future<void> _markAllRead() async {
    setState(() => _items = [for (final x in _items) x.markRead()]);
    NotificationService.instance.unread.value = 0;
    try {
      await context.read<ApiService>().post('/notifications/read', {'all': true});
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  final _busy = <int>{};

  /// Accept / decline a connect request right from the notification.
  Future<void> _respond(AppNotification n, String action) async {
    final actor = n.actor;
    if (actor == null || _busy.contains(n.id)) return;
    setState(() => _busy.add(n.id));
    try {
      final status = await ChatService().respondToMatch(context.read<ApiService>(), userId: actor.id, action: action);
      if (!mounted) return;
      setState(() => _items = [
            for (final x in _items) x.id == n.id ? x.copyWith(isRead: true, requestStatus: status) : x,
          ]);
      if (!n.isRead) {
        final svc = NotificationService.instance;
        svc.unread.value = (svc.unread.value - 1).clamp(0, 999);
      }
      showTgSnack(context, status == 'accepted' ? 'You and ${actor.name} are now study partners' : 'Request declined');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy.remove(n.id));
    }
  }

  void _open(AppNotification n) {
    _markRead(n);
    final deck = n.deck;
    if (n.actor != null && (n.type == 'connect_request' || n.type == 'connect_accepted')) {
      UserProfileSheet.show(context, userId: n.actor!.id);
    } else if (deck != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => PracticeScreen(deck: deck, canEdit: true)));
    } else if (n.type == 'error') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const DeckBuilderScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _items.any((n) => !n.isRead);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (hasUnread)
            IconButton(icon: const Icon(Icons.done_all), tooltip: 'Mark all as read', onPressed: _markAllRead),
          IconButton(
            icon: const Icon(Icons.event_repeat),
            tooltip: 'Scheduled decks',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DeckBuilderScreen())),
          ),
        ],
        bottom: _checking
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  backgroundColor: kDivider,
                  valueColor: AlwaysStoppedAnimation(kPrimary),
                ),
              )
            : null,
      ),
      body: _loading
          ? const TgSkeletonList(count: 6)
          : RefreshIndicator(
              color: kPrimary,
              onRefresh: () async {
                await _checkForNewDecks();
                await _load();
              },
              child: _buildBody(),
            ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load notifications",
          message: _error,
          actionLabel: 'Try again',
          onAction: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    if (_items.isEmpty) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.notifications_none,
          title: 'No notifications yet',
          message: 'Connect requests, new partners and your scheduled AI decks will show up here.',
          actionLabel: 'Schedule a deck',
          onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DeckBuilderScreen())),
        ),
      );
    }

    final children = <Widget>[];
    String? lastDay;
    for (var i = 0; i < _items.length; i++) {
      final n = _items[i];
      final day = formatDay(n.createdAt);
      if (day != lastDay) {
        children.add(Container(
          color: context.tg.bg,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Text(day, style: tgStyle(13.5, w: FontWeight.w500, color: context.tg.sub)),
        ));
        lastDay = day;
      }
      final next = i + 1 < _items.length ? _items[i + 1] : null;
      children.add(FadeSlideIn(
        key: ValueKey('n-${n.id}'),
        delay: Duration(milliseconds: 30 * (i < 10 ? i : 10)),
        child: _NotificationRow(
          n: n,
          showDivider: next != null && formatDay(next.createdAt) == day,
          onTap: () => _open(n),
          busy: _busy.contains(n.id),
          onAccept: () => _respond(n, 'accept'),
          onDecline: () => _respond(n, 'decline'),
        ),
      ));
    }
    return ListView(physics: const AlwaysScrollableScrollPhysics(), children: children);
  }
}

class _NotificationRow extends StatelessWidget {
  final AppNotification n;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final bool busy;

  const _NotificationRow({
    required this.n,
    required this.showDivider,
    required this.onTap,
    required this.onAccept,
    required this.onDecline,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final (IconData icon, List<Color> colors) = switch (n.type) {
      'deck_ready' => (Icons.style, const [Color(0xFF72D5FD), Color(0xFF2A9EF1)]),
      'error' => (Icons.error_outline, const [Color(0xFFFF885E), Color(0xFFFF516A)]),
      'connect_request' => (Icons.person_add_alt_1, const [Color(0xFF82B1FF), Color(0xFF665FFF)]),
      'connect_accepted' => (Icons.handshake_outlined, const [Color(0xFFA0DE7E), Color(0xFF54CB68)]),
      _ => (Icons.notifications_none, const [Color(0xFFFFCD6A), Color(0xFFFFA85C)]),
    };
    final actor = n.actor;
    final avatar = actor != null
        ? TgAvatar(name: actor.name, size: 48, imageUrl: actor.avatarUrl)
        : TgAvatar(name: n.title, size: 48, icon: icon, colors: colors);
    return Material(
      color: n.isRead ? c.surface : kPrimary.withValues(alpha: c.isDark ? 0.12 : 0.05),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: avatar,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(0, 12, 14, 12),
                  decoration: BoxDecoration(
                    border: showDivider ? Border(bottom: BorderSide(color: c.divider, width: 0.7)) : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(n.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tgStyle(16, w: n.isRead ? FontWeight.w400 : FontWeight.w600)),
                          ),
                          const SizedBox(width: 8),
                          Text(timeAgo(n.createdAt), style: tgStyle(13, color: n.isRead ? c.sub : kPrimary)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text(n.body,
                                maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: tgStyle(14.5, color: c.sub, height: 1.3)),
                          ),
                          if (!n.isRead) ...[
                            const SizedBox(width: 8),
                            Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(color: kPrimary, shape: BoxShape.circle),
                            ),
                          ],
                        ],
                      ),
                      if (n.isPendingRequest) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 38,
                                child: FilledButton(
                                  onPressed: busy ? null : onAccept,
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    textStyle: tgStyle(14, w: FontWeight.w600),
                                  ),
                                  child: busy
                                      ? const SizedBox(
                                          width: 16, height: 16,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                      : const Text('Accept'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: SizedBox(
                                height: 38,
                                child: OutlinedButton(
                                  onPressed: busy ? null : onDecline,
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    textStyle: tgStyle(14, w: FontWeight.w600),
                                  ),
                                  child: const Text('Decline'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else if (n.type == 'connect_request' && n.requestStatus != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          n.requestStatus == 'accepted' ? '✓ Accepted · you are study partners' : 'Declined',
                          style: tgStyle(13, w: FontWeight.w600, color: n.requestStatus == 'accepted' ? kSuccess : c.sub),
                        ),
                      ],
                      if (n.deck != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: kPrimary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.play_arrow_rounded, size: 16, color: kPrimary),
                              const SizedBox(width: 2),
                              Text('Practise ${n.deck!.cardCount} cards',
                                  style: tgStyle(13, w: FontWeight.w500, color: kPrimary)),
                            ],
                          ),
                        ),
                      ],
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

/// App-bar bell with an unread badge.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: NotificationService.instance.unread,
      builder: (_, count, __) => IconButton(
        tooltip: 'Notifications',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
        icon: Badge(
          isLabelVisible: count > 0,
          backgroundColor: kDanger,
          label: Text(count > 99 ? '99+' : '$count'),
          child: Icon(count > 0 ? Icons.notifications : Icons.notifications_outlined),
        ),
      ),
    );
  }
}
