import 'dart:async';
import 'package:flutter/material.dart';
import '../../widgets/cached_image.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app_theme.dart';
import '../../models/group_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../models/social_models.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../utils/image_presets.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/animations.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/user_profile_sheet.dart';

const _shareChannel = MethodChannel('com.revisiondeck.app/share');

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

/// Opens the native Android share sheet, falling back to clipboard copy.
Future<void> shareInviteText(BuildContext context, String text, {String? subject}) async {
  try {
    await _shareChannel.invokeMethod('shareText', {'text': text, 'subject': subject});
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showTgSnack(context, 'Invite copied to clipboard');
  }
}

/// Telegram-style Group Info screen (group avatar edit, invite link, add member, members, Media/Links/Polls).
class GroupInfoScreen extends StatefulWidget {
  final GroupModel group;

  const GroupInfoScreen({super.key, required this.group});

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  final _chat = ChatService();
  late GroupModel _group = widget.group;
  GroupInfoData? _info;
  bool _loading = true;
  bool _uploadingAvatar = false;
  bool _resettingInvite = false;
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
      final info = await _chat.fetchGroupInfo(context.read<ApiService>(), _group.id);
      if (mounted) {
        setState(() {
          _info = info;
          if (info.group != null) _group = info.group!;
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

  bool get _isCreator =>
      _info?.isCreator == true ||
      (_group.creatorId.isNotEmpty && _group.creatorId == ApiService.currentUid);

  Future<void> _changeGroupPhoto() async {
    if (!_isCreator || _uploadingAvatar) return;
    final picker = ImagePicker();
    ImageSource? source;
    await showTgActions(
      context,
      title: 'Group photo',
      actions: [
        TgAction(Icons.photo_library_outlined, 'Choose from gallery', () => source = ImageSource.gallery),
        TgAction(Icons.photo_camera_outlined, 'Take a photo', () => source = ImageSource.camera),
      ],
    );
    if (source == null || !mounted) return;
    XFile? file;
    try {
      file = await pickOptimizedImage(picker, source!, ImageUploadUse.avatar);
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not open image picker.');
      return;
    }
    if (file == null || !mounted) return;

    setState(() => _uploadingAvatar = true);
    try {
      final url = await _chat.uploadGroupAvatar(
        context.read<ApiService>(),
        groupId: _group.id,
        filePath: file.path,
      );
      if (!mounted) return;
      if (url.isNotEmpty) {
        setState(() {
          _group = _group.copyWith(avatarUrl: url);
        });
      }
      showTgSnack(context, 'Group photo updated');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _openAddMember() async {
    final added = await showModalBottomSheet<GroupMemberInfo>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddMemberSheet(groupId: _group.id),
    );
    if (added != null && mounted) {
      showTgSnack(context, '${added.name} added to ${_group.name}');
      _load();
    }
  }

  Future<void> _copyInvite(String link, String code) async {
    await Clipboard.setData(ClipboardData(text: link.isNotEmpty ? link : code));
    if (mounted) showTgSnack(context, 'Invite link copied');
  }

  Future<void> _shareInvite(String link, String code) async {
    final text = 'Join my study group "${_group.name}" on RevisionDeck!\n'
        'Invite code: $code\n$link';
    await shareInviteText(context, text, subject: 'Join ${_group.name} on RevisionDeck');
  }

  Future<void> _resetInvite() async {
    if (_resettingInvite) return;
    final ok = await confirmTg(
      context,
      title: 'Reset invite link',
      message: 'Anyone with the old link or code will no longer be able to join. Continue?',
      confirmLabel: 'Reset',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _resettingInvite = true);
    try {
      final next = await _chat.resetGroupInvite(context.read<ApiService>(), _group.id);
      if (!mounted) return;
      setState(() {
        _group = _group.copyWith(inviteCode: next.inviteCode, inviteLink: next.inviteLink);
        if (_info != null) {
          _info = GroupInfoData(
            group: _group,
            isCreator: _info!.isCreator,
            inviteCode: next.inviteCode,
            inviteLink: next.inviteLink,
            members: _info!.members,
            media: _info!.media,
            links: _info!.links,
            polls: _info!.polls,
          );
        }
      });
      showTgSnack(context, 'Invite link refreshed');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _resettingInvite = false);
    }
  }

  void _openImage(GroupMediaItem item) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(child: InteractiveViewer(child: cachedImage(item.imageUrl, fit: BoxFit.contain))),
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
    final g = _group;
    final info = _info;
    final inviteLink = info?.inviteLink.isNotEmpty == true ? info!.inviteLink : (g.inviteLink ?? '');
    final inviteCode = info?.inviteCode.isNotEmpty == true ? info!.inviteCode : (g.inviteCode ?? '');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _group);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          title: const Text('Group info'),
          actions: [
            if (_isCreator)
              IconButton(
                icon: const Icon(Icons.person_add_outlined),
                tooltip: 'Add member',
                onPressed: _openAddMember,
              ),
          ],
        ),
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
                              margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: c.divider),
                              ),
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  GestureDetector(
                                    onTap: _isCreator ? _changeGroupPhoto : null,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        TgAvatar(name: g.name, size: 68, imageUrl: g.avatarUrl),
                                        if (_isCreator)
                                          Positioned(
                                            right: -2,
                                            bottom: -2,
                                            child: Container(
                                              width: 24,
                                              height: 24,
                                              decoration: BoxDecoration(
                                                color: kPrimary,
                                                shape: BoxShape.circle,
                                                border: Border.all(color: c.surface, width: 2),
                                              ),
                                              child: _uploadingAvatar
                                                  ? const Padding(
                                                      padding: EdgeInsets.all(4),
                                                      child: CircularProgressIndicator(
                                                          strokeWidth: 2, color: Colors.white),
                                                    )
                                                  : const Icon(Icons.camera_alt, size: 12, color: Colors.white),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(g.name, style: tgStyle(20, w: FontWeight.w700, color: c.text)),
                                        const SizedBox(height: 3),
                                        Text(
                                          [
                                            '${info.members.length} ${info.members.length == 1 ? 'member' : 'members'}',
                                            if (g.exam.isNotEmpty) g.exam,
                                            if (g.streak > 0) '${g.streak}-day streak',
                                          ].join(' · '),
                                          style: tgStyle(14, color: c.sub),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (inviteCode.isNotEmpty) ...[
                              TgSection(
                                header: 'Invite & members',
                                children: [
                                  if (_isCreator)
                                    TgSettingsRow(
                                      icon: Icons.add_a_photo_outlined,
                                      title: 'Change group photo',
                                      onTap: _changeGroupPhoto,
                                    ),
                                  if (_isCreator)
                                    TgSettingsRow(
                                      icon: Icons.person_add_outlined,
                                      title: 'Add member',
                                      subtitle: 'Search aspirants by name, email or phone',
                                      chevron: true,
                                      onTap: _openAddMember,
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 38,
                                              height: 38,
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
                                                  Text(
                                                    inviteLink,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: tgStyle(14.5, w: FontWeight.w500, color: kPrimary),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text('Code: $inviteCode', style: tgStyle(12.5, color: c.sub)),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                onPressed: () => _copyInvite(inviteLink, inviteCode),
                                                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                                                icon: const Icon(Icons.copy_rounded, size: 17),
                                                label: const Text('Copy'),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: FilledButton.icon(
                                                onPressed: () => _shareInvite(inviteLink, inviteCode),
                                                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                                                icon: const Icon(Icons.share_rounded, size: 17),
                                                label: const Text('Share'),
                                              ),
                                            ),
                                            if (_isCreator) ...[
                                              const SizedBox(width: 4),
                                              IconButton(
                                                tooltip: 'Reset invite link',
                                                onPressed: _resettingInvite ? null : _resetInvite,
                                                icon: _resettingInvite
                                                    ? const SizedBox(
                                                        width: 18,
                                                        height: 18,
                                                        child: CircularProgressIndicator(strokeWidth: 2),
                                                      )
                                                    : Icon(Icons.refresh_rounded, color: c.sub),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                            ],
                            TgSection(
                              header: '${info.members.length} of ${info.maxMembers} members',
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
      ),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }
}

class _AddMemberSheet extends StatefulWidget {
  final int groupId;
  const _AddMemberSheet({required this.groupId});

  @override
  State<_AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends State<_AddMemberSheet> {
  final _search = TextEditingController();
  final _chat = ChatService();
  List<GroupMemberInfo> _users = [];
  bool _loading = true;
  String? _addingId;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _runSearch();
  }

  Future<void> _runSearch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _chat.searchUsersForGroup(
        context.read<ApiService>(),
        widget.groupId,
        query: _search.text,
      );
      if (mounted) {
        setState(() {
          _users = list;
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

  Future<void> _add(GroupMemberInfo u) async {
    setState(() => _addingId = u.id);
    try {
      final member = await _chat.addGroupMember(
        context.read<ApiService>(),
        groupId: widget.groupId,
        userId: u.id,
      );
      if (mounted) Navigator.pop(context, member);
    } catch (e) {
      if (mounted) {
        setState(() => _addingId = null);
        showTgSnack(context, apiErrorMessage(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TgSheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                child: Row(
                  children: [
                    Text('Add member', style: tgStyle(18, w: FontWeight.w600)),
                    const Spacer(),
                    IconButton(icon: Icon(Icons.close, color: c.sub), onPressed: () => Navigator.pop(context)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Container(
                  decoration: BoxDecoration(
                    color: c.bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: _search,
                    autofocus: true,
                    style: tgStyle(15.5),
                    decoration: InputDecoration(
                      hintText: 'Search by name, email or phone',
                      prefixIcon: Icon(Icons.search, color: c.sub),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onChanged: (_) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 300), _runSearch);
                    },
                  ),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: _loading
                    ? const Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())
                    : _error != null
                        ? Padding(padding: const EdgeInsets.all(20), child: TgInlineError(_error!))
                        : _users.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(28),
                                child: TgEmptyState(
                                  icon: Icons.person_search_outlined,
                                  title: 'No matching users',
                                  message: 'Try a different name, email or share the invite link instead.',
                                ),
                              )
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: _users.length,
                                itemBuilder: (_, i) {
                                  final u = _users[i];
                                  final busy = _addingId == u.id;
                                  final sub = [
                                    if (u.exam.isNotEmpty) u.exam,
                                    if (u.city != null) u.city!,
                                  ].join(' · ');
                                  return FadeSlideIn(
                                    delay: Duration(milliseconds: 25 * (i < 8 ? i : 8)),
                                    child: TgListRow(
                                      leading: TgAvatar(name: u.name, size: 46, imageUrl: u.avatarUrl),
                                      title: u.name,
                                      subtitle: sub.isEmpty ? 'RevisionDeck aspirant' : sub,
                                      showDivider: i != _users.length - 1,
                                      trailingCenter: SizedBox(
                                        height: 32,
                                        child: FilledButton(
                                          onPressed: _addingId != null ? null : () => _add(u),
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(0, 32),
                                            padding: const EdgeInsets.symmetric(horizontal: 14),
                                            shape: const StadiumBorder(),
                                          ),
                                          child: busy
                                              ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child: CircularProgressIndicator(
                                                      strokeWidth: 2, color: Colors.white),
                                                )
                                              : const Text('Add'),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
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
      titleBadge: member.isPro ? const ProBadge(size: 9) : null,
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
    final thumbCachePx = ((MediaQuery.sizeOf(context).width / 3) * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(120, 480);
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
        child: Container(
          color: context.tg.bg,
          child: cachedImage(
            items[i].thumbUrl,
            fit: BoxFit.cover,
            cacheWidth: thumbCachePx,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, color: context.tg.hint),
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
