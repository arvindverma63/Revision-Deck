import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../widgets/pro_widgets.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const TgProfileButton(),
        leadingWidth: kProfileLeadingWidth,
        titleSpacing: 4,
        title: const Text('Study partners'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search public partners',
            onPressed: _openSearch,
          ),
        ],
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
          icon: Icons.forum_outlined,
          title: 'No partner chats yet',
          message: 'Search public aspirants by exam or city to connect and start chatting.',
          actionLabel: 'Find study partners',
          onAction: _openSearch,
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: 84 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (_incoming.isNotEmpty) ...[
          const TgSectionHeader('Connection requests'),
          for (var i = 0; i < _incoming.length; i++)
            _incomingRow(_incoming[i], i == _incoming.length - 1),
        ],
        if (_contacts.isNotEmpty) ...[
          if (_incoming.isNotEmpty) const TgSectionHeader('Chats & connections'),
          for (var i = 0; i < _contacts.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: 25 * (i < 8 ? i : 8)),
              child: _contactRow(_contacts[i], i == _contacts.length - 1),
            ),
        ],
      ],
    );
  }

  Widget _incomingRow(PartnerContact item, bool last) {
    final u = item.user;
    final busy = _busyIds.contains(u.id);
    final sub = [
      if (u.exam.isNotEmpty) u.exam,
      if ((u.city ?? '').isNotEmpty) u.city!,
    ].join(' · ');

    return TgListRow(
      leading: TgAvatar(
        name: u.name.isNotEmpty ? u.name : '?',
        imageUrl: u.avatarUrl,
        hasStory: item.hasStory,
        onTap: () => UserProfileSheet.show(context, userId: u.id),
      ),
      title: u.name.isNotEmpty ? u.name : 'Student',
      titleBadge: u.isPro ? const ProBadge(size: 9) : null,
      subtitle: sub.isEmpty ? 'Wants to connect with you' : '$sub · Wants to connect',
      showDivider: !last,
      onTap: () => UserProfileSheet.show(context, userId: u.id),
      trailingCenter: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 32,
            child: FilledButton(
              onPressed: busy ? null : () => _respond(u, 'accept'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 13),
                shape: const StadiumBorder(),
                textStyle: tgStyle(13.5, w: FontWeight.w500),
              ),
              child: busy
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
            onPressed: busy ? null : () => _respond(u, 'decline'),
          ),
        ],
      ),
    );
  }

  Widget _contactRow(PartnerContact item, bool last) {
    final c = context.tg;
    final u = item.user;

    String subtitle;
    if (item.hasDm && item.lastMessage != null) {
      subtitle = item.lastFromMe ? 'You: ${item.lastMessage!}' : item.lastMessage!;
    } else if (item.matchStatus == 'accepted') {
      subtitle = u.exam.isNotEmpty ? '${u.exam} · Connected' : 'Connected · Tap to message';
    } else {
      subtitle = u.exam.isNotEmpty ? '${u.exam} · Request sent' : 'Request sent · Tap to message';
    }

    String? meta;
    Color? metaColor;
    if (item.hasDm && item.lastAt != null) {
      meta = timeAgo(item.lastAt!);
      metaColor = c.hint;
    } else if (item.matchStatus == 'accepted') {
      meta = 'Connected';
      metaColor = kSuccess;
    } else if (item.matchStatus == 'pending') {
      meta = 'Sent';
      metaColor = c.sub;
    }

    return TgListRow(
      leading: TgAvatar(
        name: u.name.isNotEmpty ? u.name : '?',
        imageUrl: u.avatarUrl,
        hasStory: item.hasStory,
        onTap: () => UserProfileSheet.show(context, userId: u.id),
      ),
      title: u.name.isNotEmpty ? u.name : 'Student',
      titleBadge: u.isPro ? const ProBadge(size: 9) : null,
      titleIcon: item.isMuted ? Icons.notifications_off : null,
      meta: meta,
      metaColor: metaColor,
      subtitle: subtitle,
      showDivider: !last,
      onTap: () => _openDm(u),
      onLongPress: () => UserProfileSheet.show(context, userId: u.id),
    );
  }
}
