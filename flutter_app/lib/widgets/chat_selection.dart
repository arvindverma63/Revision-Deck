import 'package:dio/dio.dart' show Response;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_theme.dart';
import '../models/group_message_model.dart';
import '../models/group_model.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import 'chat_widgets.dart' show formatDay, formatTime;
import 'tg_widgets.dart';

// Telegram-style multi-select for chats: a selection top bar, checkable rows, Reply / Forward at
// the bottom, bulk delete and copy, and a picker to forward to partners and groups.

/// Top bar while messages are selected: close, count, Copy, Delete.
class ChatSelectionBar extends StatelessWidget implements PreferredSizeWidget {
  final int count;
  final VoidCallback onClose;
  final VoidCallback? onCopy;
  final VoidCallback onDelete;

  const ChatSelectionBar({super.key, required this.count, required this.onClose, this.onCopy, required this.onDelete});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      leading: IconButton(tooltip: 'Cancel selection', icon: const Icon(Icons.close_rounded), onPressed: onClose),
      title: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(a),
            child: child,
          ),
        ),
        child: Text('$count', key: ValueKey(count), style: tgStyle(19, w: FontWeight.w600, color: c.text)),
      ),
      actions: [
        if (onCopy != null) IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded), onPressed: onCopy),
        IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded), onPressed: onDelete),
        const SizedBox(width: 4),
      ],
    );
  }
}

/// Bottom bar while selecting (replaces the message box): Reply (one message) and Forward.
class ChatSelectionBottomBar extends StatelessWidget {
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  const ChatSelectionBottomBar({super.key, this.onReply, this.onForward});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    Widget action(IconData icon, String label, VoidCallback? onTap, {bool flip = false}) => Expanded(
          child: Opacity(
            opacity: onTap == null ? 0.38 : 1,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.flip(flipX: flip, child: Icon(icon, color: kPrimary, size: 22)),
                    const SizedBox(width: 8),
                    Text(label, style: tgStyle(15.5, w: FontWeight.w600, color: kPrimary)),
                  ],
                ),
              ),
            ),
          ),
        );
    return Material(
      color: c.surface,
      elevation: 8,
      shadowColor: Colors.black26,
      child: SafeArea(
        top: false,
        child: Row(children: [
          action(Icons.reply_rounded, 'Reply', onReply),
          Container(width: 1, height: 24, color: c.divider),
          action(Icons.reply_rounded, 'Forward', onForward, flip: true),
        ]),
      ),
    );
  }
}

/// One message row that can be selected: a check circle slides in on the left, the row tints,
/// and taps select instead of reaching the bubble (so a photo doesn't open while selecting).
class ChatSelectableRow extends StatelessWidget {
  final bool selecting;
  final bool selected;
  final bool selectable;
  final VoidCallback onToggle;
  final Widget child;

  const ChatSelectableRow({
    super.key,
    required this.selecting,
    required this.selected,
    required this.onToggle,
    required this.child,
    this.selectable = true,
  });

  @override
  Widget build(BuildContext context) {
    final show = selecting && selectable;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      color: selected ? kPrimary.withValues(alpha: 0.13) : Colors.transparent,
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: show ? 34 : 0,
                child: show ? Center(child: _Check(selected: selected)) : null,
              ),
              Expanded(child: child),
            ],
          ),
          if (selecting)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: selectable ? onToggle : null,
                onLongPress: selectable ? onToggle : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  final bool selected;
  const _Check({required this.selected});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? kPrimary : Colors.transparent,
        border: Border.all(color: selected ? kPrimary : context.tg.hint, width: 1.8),
      ),
      child: selected ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
    );
  }
}

/// Whether a message can be selected (sent, and not a poll or quiz).
bool chatMessageSelectable(GroupMessage m) => !m.pending && m.id > 0 && m.poll == null;

/// Messages as plain text for the clipboard: just the text for one, "Name, [time]" headers for several.
String chatMessagesAsText(List<GroupMessage> list, String Function(GroupMessage m) nameOf) {
  String body(GroupMessage m) {
    final t = m.message.trim();
    if (t.isNotEmpty) return t;
    if (m.media != null) return m.media!.isVideo ? '[Video]' : '[File: ${m.media!.name}]';
    if (m.imageUrl != null || m.localImagePath != null) return '[Photo]';
    return '';
  }

  if (list.length == 1) return body(list.first);
  return [
    for (final m in list) '${nameOf(m)}, [${formatDay(m.createdAt)} ${formatTime(m.createdAt)}]\n${body(m)}',
  ].join('\n\n');
}

/// Copies the selection and says so.
Future<void> copyChatMessages(
    BuildContext context, List<GroupMessage> list, String Function(GroupMessage) nameOf) async {
  await Clipboard.setData(ClipboardData(text: chatMessagesAsText(list, nameOf)));
  if (context.mounted) showTgSnack(context, list.length == 1 ? 'Message copied' : '${list.length} messages copied');
}

/// Asks how to delete [count] selected messages. Returns 'everyone', 'me' or null (cancelled).
/// [everyoneSubtitle] explains "Delete for everyone"; [everyoneNote] says why it isn't offered.
Future<String?> askDeleteMessages(
  BuildContext context, {
  required int count,
  required bool canForEveryone,
  String everyoneSubtitle = 'Remove them for everyone in this chat',
  String? everyoneNote,
}) {
  final what = count == 1 ? 'message' : '$count messages';
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.tg.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const TgSheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('Delete $what', style: tgStyle(18, w: FontWeight.w600)),
          ),
        ),
        if (canForEveryone)
          ListTile(
            leading: const Icon(Icons.delete_forever_outlined, color: kDanger),
            title: Text('Delete for everyone', style: tgStyle(15.5, color: kDanger)),
            subtitle: Text(everyoneSubtitle, style: tgStyle(12.5, color: ctx.tg.sub)),
            onTap: () => Navigator.pop(ctx, 'everyone'),
          ),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: Text('Delete for me', style: tgStyle(15.5)),
          subtitle: Text(
            !canForEveryone && everyoneNote != null ? everyoneNote : 'Only hides them in your chat',
            style: tgStyle(12.5, color: ctx.tg.sub),
          ),
          onTap: () => Navigator.pop(ctx, 'me'),
        ),
        const SizedBox(height: 6),
      ]),
    ),
  );
}

// ---------------------------------------------------------------------------------------------

/// Opens the "Forward to…" picker. [groupIds] / [dmIds] are the messages to send (from a group
/// chat or a partner chat). Returns true when they were forwarded.
Future<bool> openForwardPicker(BuildContext context,
    {List<int> groupIds = const [], List<int> dmIds = const []}) async {
  final done = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ForwardScreen(groupIds: groupIds, dmIds: dmIds),
  ));
  return done == true;
}

class _Target {
  final bool group;
  final String id;
  final String name;
  final String sub;
  final String? avatarUrl;
  const _Target({required this.group, required this.id, required this.name, required this.sub, this.avatarUrl});
  String get key => '${group ? 'g' : 'd'}:$id';
}

class ForwardScreen extends StatefulWidget {
  final List<int> groupIds;
  final List<int> dmIds;
  const ForwardScreen({super.key, this.groupIds = const [], this.dmIds = const []});

  @override
  State<ForwardScreen> createState() => _ForwardScreenState();
}

class _ForwardScreenState extends State<ForwardScreen> {
  final _search = TextEditingController();
  List<_Target> _partners = [];
  List<_Target> _groups = [];
  final Map<String, _Target> _picked = {};
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String _q = '';

  int get _count => widget.groupIds.length + widget.dmIds.length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = context.read<ApiService>();
    try {
      final results = await Future.wait<Object>([
        ChatService().fetchPartnerContacts(api),
        api.get('/groups/list'),
      ]);
      final partners = results[0] as ({List<PartnerContact> incoming, List<PartnerContact> contacts});
      final groups = ((results[1] as Response).data['data'] as List)
          .map((j) => GroupModel.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
      if (!mounted) return;
      setState(() {
        _partners = [
          for (final p in partners.contacts)
            if (p.matchStatus == 'accepted' || p.hasDm)
              _Target(
                group: false,
                id: p.user.id,
                name: p.user.name,
                sub: [p.user.exam, if ((p.user.city ?? '').isNotEmpty) p.user.city!]
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
                avatarUrl: p.user.avatarUrl,
              ),
        ];
        _groups = [
          for (final g in groups)
            _Target(
              group: true,
              id: '${g.id}',
              name: g.name,
              sub:
                  '${g.memberCount} ${g.memberCount == 1 ? 'member' : 'members'}${g.exam.isNotEmpty ? ' · ${g.exam}' : ''}',
              avatarUrl: g.avatarUrl,
            ),
        ];
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = apiErrorMessage(e);
        });
      }
    }
  }

  void _toggle(_Target t) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_picked.remove(t.key) == null) {
        if (_picked.length >= 10) {
          showTgSnack(context, 'You can forward to up to 10 chats at a time');
          return;
        }
        _picked[t.key] = t;
      }
    });
  }

  Future<void> _send() async {
    if (_picked.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final msg = await ChatService().forwardMessages(
        context.read<ApiService>(),
        groupIds: widget.groupIds,
        dmIds: widget.dmIds,
        toGroups: [
          for (final t in _picked.values)
            if (t.group) int.parse(t.id)
        ],
        toPeers: [
          for (final t in _picked.values)
            if (!t.group) t.id
        ],
      );
      if (!mounted) return;
      final names = _picked.values.map((t) => t.name).toList();
      showTgSnack(context, names.length == 1 ? '$msg · ${names.first}' : msg);
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showTgSnack(context, apiErrorMessage(e, 'Could not forward. Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    bool match(_Target t) => _q.isEmpty || t.name.toLowerCase().contains(_q) || t.sub.toLowerCase().contains(_q);
    final partners = _partners.where(match).toList();
    final groups = _groups.where(match).toList();

    Widget section(String label) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(label.toUpperCase(),
              style: tgStyle(12.5, w: FontWeight.w700, color: kPrimary).copyWith(letterSpacing: 0.8)),
        );
    Widget tile(_Target t) {
      final on = _picked.containsKey(t.key);
      return InkWell(
        onTap: () => _toggle(t),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              TgAvatar(name: t.name, size: 46, imageUrl: t.avatarUrl),
              Positioned(
                right: -2,
                bottom: -2,
                child: AnimatedScale(
                  scale: on ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: Container(
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      color: kPrimary,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.surface, width: 2),
                    ),
                    child: const Icon(Icons.check_rounded, size: 13, color: Colors.white),
                  ),
                ),
              ),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (t.group) ...[Icon(Icons.groups_rounded, size: 16, color: c.sub), const SizedBox(width: 4)],
                  Expanded(
                    child: Text(t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tgStyle(15.5, w: FontWeight.w600, color: c.text)),
                  ),
                ]),
                if (t.sub.isNotEmpty)
                  Text(t.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(13, color: c.sub)),
              ]),
            ),
          ]),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Forward to…', style: tgStyle(17.5, w: FontWeight.w600, color: c.text)),
          Text(_count == 1 ? '1 message' : '$_count messages', style: tgStyle(12.5, color: c.sub)),
        ]),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            style: tgStyle(15.5, color: c.text),
            decoration: InputDecoration(
              hintText: 'Search partners and groups',
              hintStyle: tgStyle(15, color: c.hint),
              prefixIcon: Icon(Icons.search_rounded, color: c.hint),
              filled: true,
              fillColor: c.bg,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (_picked.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final t in _picked.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                    child: InputChip(
                      label: Text(t.name, style: tgStyle(13, color: c.text)),
                      avatar: TgAvatar(name: t.name, size: 22, imageUrl: t.avatarUrl),
                      onDeleted: () => _toggle(t),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4))
              : _error != null
                  ? _Empty(title: 'Could not load your chats', message: _error!)
                  : (partners.isEmpty && groups.isEmpty)
                      ? _Empty(
                          title: _q.isEmpty ? 'No chats yet' : 'No matches for "$_q"',
                          message: _q.isEmpty
                              ? 'Connect with a study partner or join a group to forward messages.'
                              : 'Try another name.',
                        )
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 96),
                          children: [
                            if (partners.isNotEmpty) ...[section('Partners'), ...partners.map(tile)],
                            if (groups.isNotEmpty) ...[section('Groups'), ...groups.map(tile)],
                          ],
                        ),
        ),
      ]),
      floatingActionButton: AnimatedScale(
        scale: _picked.isEmpty ? 0 : 1,
        duration: const Duration(milliseconds: 180),
        child: FloatingActionButton.extended(
          onPressed: _picked.isEmpty ? null : _send,
          backgroundColor: kPrimary,
          foregroundColor: Colors.white,
          icon: _sending
              ? const SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.send_rounded),
          label: Text(_picked.length <= 1 ? 'Send' : 'Send to ${_picked.length}'),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final String title;
  final String message;
  const _Empty({required this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.forum_outlined, size: 44, color: c.hint),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center, style: tgStyle(16, w: FontWeight.w600, color: c.text)),
          const SizedBox(height: 4),
          Text(message, textAlign: TextAlign.center, style: tgStyle(13.5, color: c.sub)),
        ]),
      ),
    );
  }
}
