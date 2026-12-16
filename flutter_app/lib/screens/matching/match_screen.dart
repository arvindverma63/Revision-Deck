import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/chat_widgets.dart' show TgTicks;
import '../../widgets/animations.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/profile_button.dart';
import '../../widgets/user_profile_sheet.dart';
import 'direct_chat_screen.dart';
import 'partner_search_screen.dart';

/// Telegram-style Partners tab: shows only active DMs, connections, and incoming requests,
/// with a dedicated Search button to discover public aspirants.
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key});

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  final _chat = ChatService();
  List<PartnerContact> _incoming = [];
  List<PartnerContact> _contacts = [];
  final Set<String> _busyIds = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await loadWithCache(
        context.read<ApiService>(),
        showCached: () => mounted && _loading,
        load: (a) => _chat.fetchPartnerContacts(a),
        apply: (res, _) {
          if (!mounted) return;
          setState(() {
            _incoming = res.incoming;
            _contacts = res.contacts;
            _error = null;
            _loading = false;
          });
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

  Future<void> _openSearch() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PartnerSearchScreen()),
    );
    if (changed == true || mounted) {
      _load();
    }
  }

  Future<void> _openDm(UserModel peer) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DirectChatScreen(peer: peer)),
    );
    if (mounted) _load();
  }

  Future<void> _respond(UserModel user, String action) async {
    setState(() => _busyIds.add(user.id));
    try {
      final status = await _chat.respondToMatch(
        context.read<ApiService>(),
        userId: user.id,
        action: action,
      );
      if (!mounted) return;
      showTgSnack(
        context,
        status == 'accepted'
            ? 'Connected with ${user.name.isNotEmpty ? user.name : 'student'}!'
            : 'Request declined',
      );
      _load();
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busyIds.remove(user.id));
    }
  }

  // ─── Filters ───
  String _filter = 'all'; // all | unread | connected | sent
  String _query = '';
  bool _searching = false;
  final _searchCtl = TextEditingController();

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  bool _matchesQuery(UserModel u) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return u.name.toLowerCase().contains(q) ||
        u.exam.toLowerCase().contains(q) ||
        (u.city ?? '').toLowerCase().contains(q);
  }

  List<PartnerContact> get _visibleContacts => _contacts.where((x) {
        if (!_matchesQuery(x.user)) return false;
        return switch (_filter) {
          'unread' => x.unread > 0,
          'connected' => x.matchStatus == 'accepted',
          'sent' => x.matchStatus == 'pending' && x.matchDirection == 'outgoing',
          _ => true,
        };
      }).toList();

  int get _unreadChats => _contacts.where((x) => x.unread > 0).length;

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      appBar: AppBar(
        leading: _searching ? null : const TgProfileButton(),
        leadingWidth: _searching ? null : kProfileLeadingWidth,
        titleSpacing: _searching ? 0 : 4,
        automaticallyImplyLeading: false,
        title: _searching
            ? TextField(
                controller: _searchCtl,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: tgStyle(16, color: c.text),
                decoration: InputDecoration(
                  hintText: 'Search your partners',
                  hintStyle: tgStyle(16, color: c.hint),
                  border: InputBorder.none,
                  prefixIcon: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: 'Close search',
                    onPressed: () => setState(() {
                      _searching = false;
                      _query = '';
                      _searchCtl.clear();
                    }),
                  ),
                ),
                onChanged: (v) => setState(() => _query = v),
              )
            : const Text('Study partners'),
        actions: [
          if (!_searching && (_contacts.isNotEmpty || _incoming.isNotEmpty))
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: 'Search your partners',
              onPressed: () => setState(() => _searching = true),
            ),
          if (!_searching)
            IconButton(
              icon: const Icon(Icons.person_add_alt_1_outlined),
              tooltip: 'Find new study partners',
              onPressed: _openSearch,
            ),
          if (_searching && _query.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Clear',
              onPressed: () => setState(() {
                _query = '';
                _searchCtl.clear();
              }),
            ),
        ],
      ),
      body: _loading
          ? const TgSkeletonList(count: 6)
          : RefreshIndicator(color: kPrimary, onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_error != null && _contacts.isEmpty && _incoming.isEmpty) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.cloud_off_outlined,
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

    if (_incoming.isEmpty && _contacts.isEmpty) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.groups_2_outlined,
          title: 'Find your study partners',
          message: 'Connect with aspirants preparing for the same exam, chat, share notes and keep each other on track.',
          actionLabel: 'Find study partners',
          onAction: _openSearch,
        ),
      );
    }

    final requests = _incoming.where((x) => _matchesQuery(x.user)).toList();
    final visible = _visibleContacts;
    final sentCount = _contacts.where((x) => x.matchStatus == 'pending' && x.matchDirection == 'outgoing').length;
    final connectedCount = _contacts.where((x) => x.matchStatus == 'accepted').length;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: 84 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (!_searching) _FindPartnersRow(onTap: _openSearch),
        if (requests.isNotEmpty) ...[
          _SectionLabel('Requests', count: requests.length),
          for (final r in requests)
            _RequestCard(
              item: r,
              busy: _busyIds.contains(r.user.id),
              onOpen: () => UserProfileSheet.show(context, userId: r.user.id),
              onAccept: () => _respond(r.user, 'accept'),
              onDecline: () => _respond(r.user, 'decline'),
            ),
        ],
        if (_contacts.isNotEmpty) ...[
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              children: [
                _FilterChip('All', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                _FilterChip('Unread',
                    count: _unreadChats,
                    selected: _filter == 'unread',
                    onTap: () => setState(() => _filter = 'unread')),
                if (connectedCount > 0)
                  _FilterChip('Connected',
                      selected: _filter == 'connected', onTap: () => setState(() => _filter = 'connected')),
                if (sentCount > 0)
                  _FilterChip('Sent',
                      count: sentCount, selected: _filter == 'sent', onTap: () => setState(() => _filter = 'sent')),
              ],
            ),
          ),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
              child: Text(
                _query.isNotEmpty
                    ? 'No partners match "$_query"'
                    : switch (_filter) {
                        'unread' => "You're all caught up",
                        'sent' => 'No pending requests',
                        _ => 'Nothing here yet',
                      },
                textAlign: TextAlign.center,
                style: tgStyle(14.5, color: context.tg.sub),
              ),
            )
          else
            for (var i = 0; i < visible.length; i++)
              FadeSlideIn(
                delay: Duration(milliseconds: 20 * (i < 8 ? i : 8)),
                child: _PartnerChatRow(
                  item: visible[i],
                  last: i == visible.length - 1,
                  onTap: () => _openDm(visible[i].user),
                  onAvatarTap: () => UserProfileSheet.show(context, userId: visible[i].user.id),
                ),
              ),
        ],
      ],
    );
  }
}

String _displayName(UserModel u) => u.name.trim().isNotEmpty ? u.name.trim() : 'Student';

/// WhatsApp-style time: 14:05 today, Yesterday, a weekday this week, else 12/03/26.
String partnerChatTime(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  String two(int v) => v.toString().padLeft(2, '0');
  if (diff <= 0) return '${two(t.hour)}:${two(t.minute)}';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][t.weekday - 1];
  return '${two(t.day)}/${two(t.month)}/${two(t.year % 100)}';
}

class _FindPartnersRow extends StatelessWidget {
  final VoidCallback onTap;
  const _FindPartnersRow({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final d = context.density;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: d.s(10)),
        child: Row(children: [
          Container(
            width: d.s(48),
            height: d.s(48),
            decoration: const BoxDecoration(color: kPrimary, shape: BoxShape.circle),
            child: const Icon(Icons.person_search_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Find study partners', style: tgStyle(16, w: FontWeight.w600, color: c.text)),
              const SizedBox(height: 2),
              Text('Search by exam, city or name', style: tgStyle(13.5, color: c.sub)),
            ]),
          ),
          Icon(Icons.chevron_right, color: c.hint),
        ]),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  final int? count;
  const _SectionLabel(this.label, {this.count});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(children: [
        Text(label.toUpperCase(), style: tgStyle(12.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
        if (count != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: kPrimary, borderRadius: BorderRadius.circular(9)),
            child: Text('$count', style: tgStyle(11.5, w: FontWeight.w700, color: Colors.white)),
          ),
        ],
      ]),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip(this.label, {required this.selected, required this.onTap, this.count = 0});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final fg = selected ? kPrimary : c.sub;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? kPrimary.withValues(alpha: c.isDark ? 0.22 : 0.12) : c.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? Colors.transparent : c.divider)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              child: Text(
                count > 0 ? '$label  $count' : label,
                style: tgStyle(13.5, w: selected ? FontWeight.w600 : FontWeight.w500, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An incoming connection request: who they are, and Accept / Decline.
class _RequestCard extends StatelessWidget {
  final PartnerContact item;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  const _RequestCard({
    required this.item,
    required this.busy,
    required this.onOpen,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final d = context.density;
    final u = item.user;
    final details = [
      if (u.exam.isNotEmpty) u.exam,
      if (u.targetYear != null) '${u.targetYear}',
      if ((u.city ?? '').isNotEmpty) u.city!,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.divider)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: EdgeInsets.all(d.s(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                TgAvatar(name: _displayName(u), imageUrl: u.avatarUrl, hasStory: item.hasStory, size: d.s(46)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text(_displayName(u),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tgStyle(15.5, w: FontWeight.w600, color: c.text)),
                      ),
                      if (u.isPro) ...[const SizedBox(width: 6), const ProBadge(size: 9)],
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      details.isEmpty ? 'Wants to study with you' : details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tgStyle(13, color: c.sub),
                    ),
                  ]),
                ),
                if (item.lastAt != null)
                  Text(timeAgo(item.lastAt!), style: tgStyle(12, color: c.hint)),
              ]),
              SizedBox(height: d.s(10)),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : onDecline,
                    style: OutlinedButton.styleFrom(
                      minimumSize: Size(0, d.s(38)),
                      side: BorderSide(color: c.divider),
                      foregroundColor: c.text,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: busy ? null : onAccept,
                    style: FilledButton.styleFrom(
                      minimumSize: Size(0, d.s(38)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Accept'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One partner in the list, like a WhatsApp / Telegram chat row.
class _PartnerChatRow extends StatelessWidget {
  final PartnerContact item;
  final bool last;
  final VoidCallback onTap;
  final VoidCallback onAvatarTap;
  const _PartnerChatRow({required this.item, required this.last, required this.onTap, required this.onAvatarTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final d = context.density;
    final u = item.user;
    final unread = item.unread;
    final online = item.presence?.online == true;
    final avatarSize = d.s(52);

    // Second line: last message, or where things stand when there's no chat yet.
    final Widget preview;
    if (item.hasDm && (item.lastMessage ?? '').isNotEmpty) {
      preview = Row(children: [
        if (item.lastFromMe && item.lastStatus != null) ...[
          TgTicks(status: item.lastStatus!, size: 16),
          const SizedBox(width: 3),
        ],
        Expanded(
          child: Text(
            item.lastMessage!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tgStyle(14, color: unread > 0 ? c.text : c.sub, w: unread > 0 ? FontWeight.w500 : FontWeight.w400),
          ),
        ),
      ]);
    } else {
      final pending = item.matchStatus == 'pending';
      preview = Row(children: [
        Icon(pending ? Icons.schedule_send_outlined : Icons.waving_hand_outlined,
            size: 15, color: pending ? c.sub : kPrimary),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            pending ? 'Request sent · waiting for reply' : 'Connected · say hi 👋',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tgStyle(14, color: pending ? c.sub : kPrimary),
          ),
        ),
      ]);
    }

    final details = [if (u.exam.isNotEmpty) u.exam, if ((u.city ?? '').isNotEmpty) u.city!].join(' · ');

    return InkWell(
      onTap: onTap,
      onLongPress: onAvatarTap,
      child: Padding(
        padding: EdgeInsets.only(left: 14, top: d.s(9)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTap: onAvatarTap,
            child: SizedBox(
              width: avatarSize,
              height: avatarSize,
              child: Stack(clipBehavior: Clip.none, children: [
                TgAvatar(name: _displayName(u), imageUrl: u.avatarUrl, hasStory: item.hasStory, size: avatarSize),
                if (online)
                  Positioned(
                    right: 1,
                    bottom: 1,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: kSuccess,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.bg, width: 2.5),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: EdgeInsets.only(right: 14, bottom: d.s(10)),
              decoration: BoxDecoration(
                border: last ? null : Border(bottom: BorderSide(color: c.divider, width: 0.6)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  // The name takes all the room left after the time; badges stay right after it.
                  Expanded(
                    child: Row(children: [
                      Flexible(
                        child: Text(_displayName(u),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tgStyle(16, w: unread > 0 ? FontWeight.w700 : FontWeight.w600, color: c.text)),
                      ),
                      if (u.isPro) ...[const SizedBox(width: 6), const ProBadge(size: 9)],
                      if (item.isMuted) ...[
                        const SizedBox(width: 5),
                        Icon(Icons.volume_off_rounded, size: 15, color: c.hint),
                      ],
                    ]),
                  ),
                  const SizedBox(width: 8),
                  if (item.lastAt != null)
                    Text(
                      partnerChatTime(item.lastAt!),
                      style: tgStyle(12.5,
                          w: unread > 0 ? FontWeight.w600 : FontWeight.w400,
                          color: unread > 0 && !item.isMuted ? kPrimary : c.hint),
                    ),
                ]),
                if (details.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(details,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(12.5, color: c.hint)),
                  ),
                const SizedBox(height: 3),
                Row(children: [
                  Expanded(child: preview),
                  if (unread > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: item.isMuted ? c.hint : kPrimary,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(unread > 99 ? '99+' : '$unread',
                          style: tgStyle(12, w: FontWeight.w700, color: Colors.white)),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
