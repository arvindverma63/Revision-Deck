import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app_theme.dart';
import '../../models/group_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../models/social_models.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/user_profile_sheet.dart';

/// Opens a URL in an external browser, copying to clipboard if no handler is available.
Future<void> openChatLink(BuildContext context, String rawUrl) async {
  final normalized = normalizeLinkUrl(rawUrl);
  final uri = Uri.tryParse(normalized);
  if (uri == null) return;
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: normalized));
      if (context.mounted) showTgSnack(context, 'Link copied to clipboard');
    }
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: normalized));
    if (context.mounted) showTgSnack(context, 'Link copied to clipboard');
  }
}

/// Telegram-style Group Info screen (members with profiles, shared Media / Links / Polls tabs).
class GroupInfoScreen extends StatefulWidget {
  final GroupModel group;

  const GroupInfoScreen({super.key, required this.group});

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  GroupInfoData? _info;
  bool _loading = true;
  String? _error;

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
      final info = await ChatService().fetchGroupInfo(context.read<ApiService>(), widget.group.id);
      if (mounted) {
        setState(() {
          _info = info;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = apiErrorMessage(e);
        });
      }
    }
  }

  void _openImage(GroupMediaItem item) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(child: InteractiveViewer(child: Image.network(item.imageUrl, fit: BoxFit.contain))),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            if (item.caption.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: SafeArea(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(item.caption,
                        textAlign: TextAlign.center,
                        style: tgStyle(14.5, color: Colors.white)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final g = widget.group;
    final info = _info;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: const Text('Group info')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_error != null || info == null)
              ? TgEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: "Couldn't load group info",
                  message: _error,
                  actionLabel: 'Try again',
                  onAction: _load,
                )
              : NestedScrollView(
                  headerSliverBuilder: (_, __) => [
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          Container(
                            color: c.header,
                            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                            child: Row(
                              children: [
                                TgAvatar(name: g.name, size: 64),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(g.name, style: tgStyle(20, w: FontWeight.w500, color: Colors.white)),
                                      const SizedBox(height: 3),
                                      Text(
                                        [
                                          '${info.members.length} ${info.members.length == 1 ? 'member' : 'members'}',
                                          if (g.exam.isNotEmpty) g.exam,
                                          if (g.streak > 0) '${g.streak}-day streak',
                                        ].join(' · '),
                                        style: tgStyle(14, color: Colors.white.withValues(alpha: 0.78)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TgSection(
                            header: '${info.members.length} ${info.members.length == 1 ? 'member' : 'members'}',
                            children: [
                              for (var i = 0; i < info.members.length; i++)
                                _MemberRow(
                                  member: info.members[i],
                                  showDivider: i != info.members.length - 1,
                                  onTap: () => UserProfileSheet.show(
                                    context,
                                    userId: info.members[i].id,
                                    initialUser: info.members[i],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _TabHeaderDelegate(
                        backgroundColor: c.surface,
                        dividerColor: c.divider,
                        child: TabBar(
                          controller: _tabs,
                          labelColor: kPrimary,
                          unselectedLabelColor: c.sub,
                          indicatorColor: kPrimary,
                          indicatorSize: TabBarIndicatorSize.label,
                          tabs: [
                            Tab(text: 'Media (${info.media.length})'),
                            Tab(text: 'Links (${info.links.length})'),
                            Tab(text: 'Polls (${info.polls.length})'),
                          ],
                        ),
                      ),
                    ),
                  ],
                  body: Container(
                    color: c.surface,
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        _MediaTab(items: info.media, onTap: _openImage),
                        _LinksTab(items: info.links),
                        _PollsTab(items: info.polls),
                      ],
                    ),
                  ),
                ),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }
}

class _MemberRow extends StatelessWidget {
  final GroupMemberInfo member;
  final bool showDivider;
  final VoidCallback onTap;

  const _MemberRow({required this.member, required this.showDivider, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final sub = [
      if (member.exam.isNotEmpty) member.exam,
      if (member.city != null) member.city!,
      if (member.streak > 0) '🔥 ${member.streak}d',
    ].join(' · ');

    return TgListRow(
      leading: TgAvatar(
        name: member.name,
        size: 46,
        imageUrl: member.avatarUrl,
        hasStory: member.hasStory,
      ),
      title: member.name,
      meta: member.isCreator ? 'admin' : null,
      metaColor: kPrimary,
      subtitle: sub.isEmpty ? 'Tap to view profile' : sub,
      trailingCenter: Icon(Icons.chevron_right, color: c.hint, size: 20),
      showDivider: showDivider,
      onTap: onTap,
    );
  }
}

class _MediaTab extends StatelessWidget {
  final List<GroupMediaItem> items;
  final ValueChanged<GroupMediaItem> onTap;

  const _MediaTab({required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const TgEmptyState(
        icon: Icons.photo_library_outlined,
        title: 'No shared media yet',
        message: 'Photos shared in this group will appear here.',
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => GestureDetector(
        onTap: () => onTap(items[i]),
        child: Image.network(
          items[i].imageUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: context.tg.bg,
            child: Icon(Icons.broken_image_outlined, color: context.tg.hint),
          ),
        ),
      ),
    );
  }
}

class _LinksTab extends StatelessWidget {
  final List<GroupLinkItem> items;

  const _LinksTab({required this.items});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    if (items.isEmpty) {
      return const TgEmptyState(
        icon: Icons.link_off,
        title: 'No shared links yet',
        message: 'Links shared in chat messages will be listed here.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(indent: 68),
      itemBuilder: (_, i) {
        final item = items[i];
        final firstUrl = item.urls.first;
        return InkWell(
          onTap: () => openChatLink(context, firstUrl),
          onLongPress: () async {
            await Clipboard.setData(ClipboardData(text: firstUrl));
            if (context.mounted) showTgSnack(context, 'Link copied');
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: kPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.link_rounded, color: kPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final url in item.urls)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tgStyle(14.5, w: FontWeight.w500, color: kPrimary),
                          ),
                        ),
                      Text(
                        item.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: tgStyle(13.5, color: c.text),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${item.userName} · ${formatDay(item.createdAt)} ${formatTime(item.createdAt)}',
                        style: tgStyle(12, color: c.sub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PollsTab extends StatelessWidget {
  final List<GroupPollItem> items;

  const _PollsTab({required this.items});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    if (items.isEmpty) {
      return const TgEmptyState(
        icon: Icons.poll_outlined,
        title: 'No polls or quizzes yet',
        message: 'Create a voting poll or AI quiz in chat to see it here.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(indent: 68),
      itemBuilder: (_, i) {
        final item = items[i];
        final p = item.poll;
        final badgeColor = p.isQuiz ? const Color(0xFF7B6CF6) : kPrimary;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(p.isQuiz ? Icons.lightbulb_rounded : Icons.poll_rounded, color: badgeColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.question, style: tgStyle(15, w: FontWeight.w500)),
                    const SizedBox(height: 3),
                    Text(
                      '${p.isQuiz ? 'Quiz' : 'Poll'} · ${p.totalVoters} ${p.totalVoters == 1 ? 'vote' : 'votes'} · by ${item.userName} · ${timeAgo(item.createdAt)}',
                      style: tgStyle(12.5, color: c.sub),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TabHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Color backgroundColor;
  final Color dividerColor;
  final Widget child;

  const _TabHeaderDelegate({
    required this.backgroundColor,
    required this.dividerColor,
    required this.child,
  });

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(bottom: BorderSide(color: dividerColor, width: 0.7)),
      ),
      child: child,
    );
  }

  @override
  bool shouldRebuild(_TabHeaderDelegate oldDelegate) =>
      oldDelegate.backgroundColor != backgroundColor || oldDelegate.dividerColor != dividerColor;
}
