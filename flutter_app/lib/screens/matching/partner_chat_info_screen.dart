import 'package:flutter/material.dart';
import '../../widgets/cached_image.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/group_message_model.dart';
import '../../models/social_models.dart' show extractUrls;
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../widgets/chat_widgets.dart' show formatDay, formatTime;
import '../../widgets/tg_widgets.dart';
import '../../widgets/user_profile_sheet.dart';
import '../groups/group_info_screen.dart' show openChatLink;

/// Result returned when popping [PartnerChatInfoScreen] back to [DirectChatScreen].
typedef PartnerChatInfoResult = ({bool isMuted, bool cleared});

/// Telegram-style Partner Info & Shared Media/Links/Messages listing screen for DMs.
class PartnerChatInfoScreen extends StatefulWidget {
  final UserModel peer;
  final List<GroupMessage> messages;
  final bool initialMuted;

  const PartnerChatInfoScreen({
    super.key,
    required this.peer,
    required this.messages,
    required this.initialMuted,
  });

  @override
  State<PartnerChatInfoScreen> createState() => _PartnerChatInfoScreenState();
}

class _PartnerChatInfoScreenState extends State<PartnerChatInfoScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  final _chat = ChatService();
  final _search = TextEditingController();
  late bool _isMuted = widget.initialMuted;
  bool _cleared = false;
  bool _togglingMute = false;
  String _query = '';

  List<GroupMessage> get _activeMessages => _cleared ? const [] : widget.messages;

  List<GroupMessage> get _mediaItems => _activeMessages
      .where((m) => m.imageUrl != null && m.imageUrl!.trim().isNotEmpty)
      .toList()
      .reversed
      .toList();

  List<({String url, GroupMessage msg})> get _linkItems {
    final items = <({String url, GroupMessage msg})>[];
    for (final m in _activeMessages.reversed) {
      for (final u in extractUrls(m.message)) {
        items.add((url: u, msg: m));
      }
    }
    return items;
  }

  List<GroupMessage> get _filteredMessages {
    final list = _activeMessages.reversed.toList();
    if (_query.isEmpty) return list;
    final q = _query.toLowerCase();
    return list.where((m) => m.message.toLowerCase().contains(q)).toList();
  }

  Future<void> _toggleMute(bool next) async {
    if (_togglingMute) return;
    setState(() {
      _togglingMute = true;
      _isMuted = next;
    });
    try {
      final confirmed = await _chat.setDmMuted(
        context.read<ApiService>(),
        peerId: widget.peer.id,
        muted: next,
      );
      if (!mounted) return;
      setState(() {
        _isMuted = confirmed;
        _togglingMute = false;
      });
      showTgSnack(context, confirmed ? 'Notifications disabled for this chat' : 'Notifications enabled');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isMuted = !next;
        _togglingMute = false;
      });
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _clearChat() async {
    final ok = await confirmTg(
      context,
      title: 'Clear chat history',
      message: 'Remove all messages in this chat for you? ${widget.peer.name} will still keep their copy.',
      confirmLabel: 'Clear',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await _chat.clearDmHistory(context.read<ApiService>(), peerId: widget.peer.id);
      if (!mounted) return;
      setState(() => _cleared = true);
      showTgSnack(context, 'Chat cleared');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  void _openImageViewer(GroupMessage m) {
    final url = m.imageUrl;
    if (url == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: cachedImage(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  PartnerChatInfoResult get _result => (isMuted: _isMuted, cleared: _cleared);

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final p = widget.peer;
    final sub = [
      if (p.exam.isNotEmpty) p.exam,
      if ((p.city ?? '').isNotEmpty) p.city!,
      if (p.streak > 0) '${p.streak}d streak',
    ].join(' · ');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _result);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          leading: BackButton(onPressed: () => Navigator.pop(context, _result)),
          title: const Text('Partner info'),
          actions: [
            IconButton(
              icon: const Icon(Icons.person_outline),
              tooltip: 'See full profile',
              onPressed: () => UserProfileSheet.show(context, userId: p.id),
            ),
          ],
        ),
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  Container(
                    color: c.surface,
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                    child: Row(
                      children: [
                        TgAvatar(
                          name: p.name.isNotEmpty ? p.name : '?',
                          size: 60,
                          imageUrl: p.avatarUrl,
                          onTap: () => UserProfileSheet.show(context, userId: p.id),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name.isNotEmpty ? p.name : 'Student', style: tgStyle(19, w: FontWeight.w600)),
                              if (sub.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(sub, style: tgStyle(13.5, color: c.sub)),
                              ],
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: () => UserProfileSheet.show(context, userId: p.id),
                                icon: const Icon(Icons.badge_outlined, size: 17),
                                label: const Text('See profile'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 34),
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TgSection(
                    children: [
                      TgSettingsRow(
                        icon: _isMuted ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
                        title: 'Mute notifications',
                        onTap: () => _toggleMute(!_isMuted),
                        trailing: Switch(
                          value: _isMuted,
                          onChanged: _togglingMute ? null : _toggleMute,
                        ),
                      ),
                      TgSettingsRow(
                        icon: Icons.cleaning_services_outlined,
                        danger: true,
                        title: 'Clear chat history',
                        showDivider: false,
                        onTap: _clearChat,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabHeaderDelegate(
                TabBar(
                  controller: _tabs,
                  labelColor: kPrimary,
                  unselectedLabelColor: c.sub,
                  indicatorColor: kPrimary,
                  tabs: [
                    Tab(text: 'Media (${_mediaItems.length})'),
                    Tab(text: 'Links (${_linkItems.length})'),
                    Tab(text: 'Messages (${_activeMessages.length})'),
                  ],
                ),
                c.surface,
                c.divider,
              ),
            ),
          ],
          body: TabBarView(
            controller: _tabs,
            children: [
              _buildMediaTab(c),
              _buildLinksTab(c),
              _buildMessagesTab(c),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaTab(TgColors c) {
    final items = _mediaItems;
    if (items.isEmpty) {
      return const TgEmptyState(
        icon: Icons.photo_library_outlined,
        title: 'No shared media yet',
        message: 'Photos sent in this chat appear here.',
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(6),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final m = items[i];
        return InkWell(
          onTap: () => _openImageViewer(m),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: cachedImage(m.imageUrl!, fit: BoxFit.cover),
          ),
        );
      },
    );
  }

  Widget _buildLinksTab(TgColors c) {
    final items = _linkItems;
    if (items.isEmpty) {
      return const TgEmptyState(
        icon: Icons.link_off,
        title: 'No links shared yet',
        message: 'URLs shared with this partner will show up here.',
      );
    }
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: c.divider),
      itemBuilder: (_, i) {
        final item = items[i];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: kPrimary.withValues(alpha: 0.12),
            child: const Icon(Icons.link, color: kPrimary),
          ),
          title: Text(item.url, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: tgStyle(14.5, w: FontWeight.w500, color: kPrimary)),
          subtitle: Text(
            '${item.msg.message} · ${formatDay(item.msg.createdAt)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tgStyle(12.5, color: c.sub),
          ),
          onTap: () => openChatLink(context, item.url),
        );
      },
    );
  }

  Widget _buildMessagesTab(TgColors c) {
    final items = _filteredMessages;
    return Column(
      children: [
        Container(
          color: c.surface,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v.trim()),
            decoration: InputDecoration(
              hintText: 'Search messages in this chat',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
            ),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const TgEmptyState(
                  icon: Icons.chat_bubble_outline,
                  title: 'No messages found',
                  message: 'Try a different keyword or start chatting.',
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: c.divider),
                  itemBuilder: (_, i) {
                    final m = items[i];
                    final who = m.userId == ApiService.currentUid ? 'You' : widget.peer.name;
                    final text = m.message.isNotEmpty ? m.message : (m.imageUrl != null ? 'Photo' : '');
                    return ListTile(
                      title: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: tgStyle(14.5)),
                      subtitle: Text(
                        '$who · ${formatDay(m.createdAt)} at ${formatTime(m.createdAt)}${m.edited ? ' · edited' : ''}',
                        style: tgStyle(12, color: c.sub),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }
}

class _TabHeaderDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final Color bg;
  final Color divider;

  _TabHeaderDelegate(this.tabBar, this.bg, this.divider);

  @override
  double get minExtent => tabBar.preferredSize.height + 1;
  @override
  double get maxExtent => tabBar.preferredSize.height + 1;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: bg,
      child: Column(
        children: [
          tabBar,
          Divider(height: 1, color: divider),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TabHeaderDelegate old) =>
      bg != old.bg || divider != old.divider || tabBar != old.tabBar;
}
