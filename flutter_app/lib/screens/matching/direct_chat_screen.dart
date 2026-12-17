import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/group_message_model.dart';
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../services/notification_service.dart';
import '../../utils/image_presets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/user_profile_sheet.dart';
import '../../widgets/chat_media_widgets.dart';
import '../../widgets/chat_typing.dart';
import '../media/media_send.dart';
import '../groups/group_info_screen.dart' show openChatLink;
import '../../widgets/chat_photo_viewer.dart';
import '../../widgets/chat_selection.dart';
import 'partner_chat_info_screen.dart';

/// 1-on-1 Telegram-style direct chat between any two study partners.
class DirectChatScreen extends StatefulWidget {
  final UserModel peer;

  const DirectChatScreen({super.key, required this.peer});

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _input = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _picker = ImagePicker();
  final _chat = ChatService();

  List<GroupMessage> _messages = [];
  bool _loading = true;
  bool _syncing = false;
  bool _fcmEnabled = false;
  bool _isMuted = false;
  ChatReceipts? _receipts;
  ChatPresence? _presence;
  bool _searching = false;
  String _searchQuery = '';
  String? _error;
  String? _pendingImagePath;
  GroupMessage? _editingMessage;
  String _myName = 'Student';
  int _tempId = -1;

  // Replies
  final _scroll = ScrollController();
  final _inputFocus = FocusNode();
  final _anchors = ChatAnchors();
  MessageReply? _replyTo;
  int? _highlightId;
  Timer? _highlightTimer;

  void _startReply(GroupMessage m) {
    if (m.pending || m.id <= 0) return;
    if (_editingMessage != null) _cancelEdit();
    setState(() => _replyTo = MessageReply.of(m));
    _inputFocus.requestFocus();
  }

  Future<void> _jumpTo(int id) async {
    if (_searchQuery.isNotEmpty || !_messages.any((m) => m.id == id)) {
      showTgSnack(context, 'The original message is no longer loaded');
      return;
    }
    final found = await scrollToChatMessage(_scroll, () => _anchors.contextOf(id));
    if (!found || !mounted) return;
    setState(() => _highlightId = id);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _highlightId = null);
    });
  }

  StreamSubscription<Map<String, dynamic>>? _fcmSub;
  Timer? _pollTimer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    NotificationService.activeChatKey = 'dm_${widget.peer.id}';
    NotificationService.instance.clearPartnersUnread();
    _loadName();
    _initChat();
    _lifecycle = AppLifecycleListener(onResume: _syncNew, onPause: () => _typingOut.stop());
    _typingOut = TypingSender(context.read<ApiService>(), {'kind': 'dm', 'peer_id': widget.peer.id});
    _input.addListener(_onInputChanged);
    _typing.addListener(() {
      if (mounted) setState(() {});
    });
  }

  // Live typing, both ways.
  final _typing = TypingWatcher();
  late final TypingSender _typingOut;
  String _lastInput = '';

  void _onInputChanged() {
    final text = _input.text;
    if (text == _lastInput) return;
    _lastInput = text;
    if (_editingMessage == null) _typingOut.onChanged(text);
  }

  void _applyPeerTyping(bool typing) =>
      _typing.fromServer(typing ? [(id: widget.peer.id, name: widget.peer.name)] : const []);

  Future<void> _loadName() async {
    try {
      final me = await context.read<ApiService>().me();
      final name = (me['name'] as String?) ?? '';
      if (name.isNotEmpty && mounted) setState(() => _myName = name);
    } catch (_) {
      final display = FirebaseAuth.instance.currentUser?.displayName;
      if (display != null && display.isNotEmpty) _myName = display;
    }
  }

  int get _lastConfirmedId {
    var maxId = 0;
    for (final m in _messages) {
      if (!m.pending && m.id > maxId) maxId = m.id;
    }
    return maxId;
  }

  Future<void> _initChat() async {
    final api = context.read<ApiService>();
    final myUid = ApiService.currentUid ?? '';
    setState(() {
      _loading = true;
      _error = null;
    });

    // Saved messages show instantly (and offline) while the server is asked.
    var showingSaved = false;
    if (_messages.isEmpty) {
      try {
        final saved = await _chat.fetchDmMessages(api.cacheOnly, widget.peer.id);
        if (mounted && _messages.isEmpty && saved.messages.isNotEmpty) {
          setState(() {
            _messages =
                GroupMessage.applyReactions(saved.messages, saved.reactions, fromId: _windowStart(saved.activeIds));
            _receipts = saved.receipts;
            _presence = saved.presence;
            _isMuted = saved.isMuted;
            _loading = false;
          });
          showingSaved = true;
        }
      } catch (_) {}
    }

    if (myUid.isNotEmpty) {
      await _chat.subscribeToDm(myUid, widget.peer.id);
      _fcmSub ??= _chat.dmRealtimeEvents(myUid, widget.peer.id).listen(_onRealtime);
    }

    try {
      final res = await _chat.fetchDmMessages(api, widget.peer.id);
      if (!mounted) return;
      setState(() {
        // The server's list replaces saved messages (some may have been deleted); keep unsent ones.
        final base = showingSaved ? _messages.where((m) => m.pending).toList() : _messages;
        _messages = GroupMessage.applyReactions(
          GroupMessage.mergeMessages(base, res.messages),
          res.reactions,
          fromId: _windowStart(res.activeIds),
        );
        _receipts = res.receipts;
        _presence = res.presence;
        _fcmEnabled = res.fcmEnabled;
        _isMuted = res.isMuted;
        _loading = false;
        _error = null;
      });
      _applyPeerTyping(res.peerTyping);
      _startPollTimer();
    } catch (e) {
      if (!mounted) return;
      if (showingSaved) {
        _startPollTimer(); // keep the saved messages; polling picks up once the network is back
        return;
      }
      setState(() {
        _loading = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  /// The oldest message id the server sent reactions for (it covers the latest 100).
  static int _windowStart(List<int> activeIds) => activeIds.isEmpty ? 0 : activeIds.reduce((a, b) => a < b ? a : b);

  void _startPollTimer() {
    _pollTimer?.cancel();
    final interval = Duration(seconds: _fcmEnabled ? 20 : 5);
    // Skip while the app is in the background: each request costs a DB connection on shared hosting.
    _pollTimer = Timer.periodic(interval, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) _syncNew();
    });
  }

  void _onRealtime(Map<String, dynamic> data) {
    if (!mounted) return;
    final type = data['type']?.toString();
    if (type == 'direct_chat_receipt' || type == 'chat_reaction') {
      _syncNew();
      return;
    }
    if (type == 'chat_typing') {
      if ('${data['user_id']}' == widget.peer.id) {
        _typing.set(widget.peer.id, widget.peer.name, data['typing'] == '1');
      }
      return;
    }
    if (type == 'direct_chat' && '${data['sender_id']}' == widget.peer.id) _typing.clear(widget.peer.id);
    if (type == 'direct_chat_delete') {
      final ids = {
        for (final s in '${data['message_ids'] ?? data['message_id'] ?? ''}'.split(','))
          if ((int.tryParse(s.trim()) ?? 0) > 0) int.parse(s.trim()),
      };
      if (ids.isNotEmpty) {
        setState(() {
          _messages = _messages.where((m) => !ids.contains(m.id)).toList();
          _selected.removeAll(ids);
        });
      }
      return;
    }

    final msg = GroupMessage.fromDmFcmData(data);
    if (msg == null) {
      _syncNew();
      return;
    }
    final prevLast = _lastConfirmedId;
    setState(() {
      _messages = GroupMessage.mergeMessages(_messages, [msg]);
    });
    if (type == 'direct_chat' && prevLast > 0 && msg.id > prevLast + 1) {
      _syncNew();
    }
  }

  Future<void> _syncNew() async {
    if (_loading || _syncing || !mounted) return;
    _syncing = true;
    try {
      final res = await _chat.fetchDmMessages(
        context.read<ApiService>(),
        widget.peer.id,
        afterId: _lastConfirmedId,
      );
      if (!mounted) return;
      final fcmChanged = res.fcmEnabled != _fcmEnabled;
      final mutedChanged = res.isMuted != _isMuted;
      _applyPeerTyping(res.peerTyping);

      // Apply incoming new messages, edited messages, and remove any deleted-for-everyone IDs
      final activeSet = res.activeIds.toSet();
      var next = _messages;
      var updated = false;

      if (res.activeIds.isNotEmpty) {
        final filtered = next.where((m) => m.pending || activeSet.contains(m.id)).toList();
        if (filtered.length != next.length) {
          next = filtered;
          updated = true;
        }
      }
      if (res.editedMessages.isNotEmpty) {
        final editedById = {for (final m in res.editedMessages) m.id: m};
        next = [
          for (final m in next)
            if (editedById.containsKey(m.id) &&
                (editedById[m.id]!.message != m.message || editedById[m.id]!.edited != m.edited))
              (() {
                updated = true;
                return editedById[m.id]!.copyWith(reactions: m.reactions);
              })()
            else
              m,
        ];
      }
      if (res.messages.isNotEmpty) {
        next = GroupMessage.mergeMessages(next, res.messages);
        updated = true;
      }
      final withReactions = GroupMessage.applyReactions(next, res.reactions, fromId: _windowStart(res.activeIds));
      if (!identical(withReactions, next)) {
        next = withReactions;
        updated = true;
      }
      final metaChanged = res.receipts != _receipts || res.presence != _presence;

      if (updated || fcmChanged || mutedChanged || metaChanged) {
        setState(() {
          _messages = next;
          _receipts = res.receipts;
          _presence = res.presence;
          _fcmEnabled = res.fcmEnabled;
          _isMuted = res.isMuted;
        });
        if (fcmChanged) _startPollTimer();
      }
    } catch (_) {
    } finally {
      _syncing = false;
    }
  }

  void _openAttachMenu() {
    if (_editingMessage != null) return;
    FocusScope.of(context).unfocus();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChatAttachSheet(
        onGallery: () => _choosePhoto(ImageSource.gallery),
        onCamera: () => _choosePhoto(ImageSource.camera),
        onVideo: () async {
          final p = await pickAndPrepareVideo(context);
          if (p != null && mounted) await _sendMedia(p);
        },
        onFile: () async {
          final p = await pickAndPrepareFile(context);
          if (p != null && mounted) await _sendMedia(p);
        },
      ),
    );
  }

  Future<void> _choosePhoto(ImageSource source) async {
    try {
      final file = await pickOptimizedImage(_picker, source, ImageUploadUse.chat);
      if (file == null || !mounted) return;
      // Crop, rotate, draw, add text or emoji before it goes to the composer.
      final edited = await editPhoto(context, file.path);
      if (edited != null && mounted) {
        setState(() => _pendingImagePath = edited);
      }
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not open image picker.');
    }
  }

  /// Uploads a video/file (shown as a pending bubble with progress), then sends the message.
  Future<void> _sendMedia(PreparedMedia p) async {
    final uid = ApiService.currentUid;
    if (uid == null) return;
    final api = context.read<ApiService>();
    final reply = _replyTo;
    final pendingId = _tempId--;
    setState(() {
      _replyTo = null;
      _messages = [
        ..._messages,
        GroupMessage(
          id: pendingId,
          groupId: 0,
          userId: uid,
          userName: _myName,
          message: p.caption,
          msgType: p.kind,
          localImagePath: p.path,
          media: p.toPendingMedia(),
          createdAt: DateTime.now(),
          pending: true,
          replyTo: reply,
        ),
      ];
    });
    try {
      final media = await uploadPreparedMedia(_chat, api, p, 'up:$pendingId');
      if (!mounted) return;
      final saved = await _chat.sendDmMessage(
        api,
        peerId: widget.peer.id,
        userName: _myName,
        message: p.caption,
        mediaId: media.id,
        replyToId: reply?.id,
      );
      if (!mounted) return;
      setState(() {
        final withoutTemp = _messages.where((m) => m.id != pendingId).toList();
        final confirmed = (saved.replyTo == null && reply != null) ? saved.copyWith(replyTo: reply) : saved;
        _messages = GroupMessage.mergeMessages(withoutTemp, [confirmed]);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages = _messages.where((m) => m.id != pendingId).toList());
      if (!isUploadCancelled(e)) {
        showTgSnack(context, apiErrorMessage(e, 'Not sent. Check your connection and try again.'));
      }
    }
  }

  Future<void> _send() async {
    final editing = _editingMessage;
    if (editing != null) {
      await _submitEdit(editing);
      return;
    }
    _typingOut.stop();

    final text = _input.text.trim();
    final imagePath = _pendingImagePath;
    final uid = ApiService.currentUid;
    if ((text.isEmpty && imagePath == null) || uid == null) return;

    final api = context.read<ApiService>();
    final reply = _replyTo;
    final pendingId = _tempId--;
    final pendingMsg = GroupMessage(
      id: pendingId,
      groupId: 0,
      userId: uid,
      userName: _myName,
      message: text,
      localImagePath: imagePath,
      createdAt: DateTime.now(),
      pending: true,
      replyTo: reply,
    );

    _input.clear();
    setState(() {
      _pendingImagePath = null;
      _replyTo = null;
      _messages = [..._messages, pendingMsg];
    });

    try {
      String? imageUrl;
      if (imagePath != null) {
        imageUrl = await _chat.uploadDmImage(api, filePath: imagePath);
      }
      final saved = await _chat.sendDmMessage(
        api,
        peerId: widget.peer.id,
        userName: _myName,
        message: text,
        imageUrl: imageUrl,
        replyToId: reply?.id,
      );
      if (!mounted) return;
      setState(() {
        final withoutTemp = _messages.where((m) => m.id != pendingId).toList();
        final confirmed = (saved.replyTo == null && reply != null) ? saved.copyWith(replyTo: reply) : saved;
        _messages = GroupMessage.mergeMessages(withoutTemp, [confirmed]);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((m) => m.id != pendingId).toList();
        if (imagePath != null && _pendingImagePath == null) _pendingImagePath = imagePath;
        _replyTo ??= reply;
      });
      if (_input.text.isEmpty && text.isNotEmpty) _input.text = text;
      showTgSnack(context, apiErrorMessage(e, 'Message not sent. Please try again.'));
    }
  }

  Future<void> _submitEdit(GroupMessage target) async {
    final newText = _input.text.trim();
    if (newText.isEmpty) {
      showTgSnack(context, 'Message cannot be empty');
      return;
    }
    if (newText == target.message.trim()) {
      _cancelEdit();
      return;
    }
    final api = context.read<ApiService>();
    _input.clear();
    setState(() {
      _editingMessage = null;
      _messages = [
        for (final m in _messages) m.id == target.id ? m.copyWith(message: newText, edited: true) : m,
      ];
    });
    try {
      final saved = await _chat.editDmMessage(api, messageId: target.id, message: newText);
      if (!mounted) return;
      setState(() {
        _messages = GroupMessage.mergeMessages(_messages, [saved]);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages = [
          for (final m in _messages) m.id == target.id ? target : m,
        ];
      });
      showTgSnack(context, apiErrorMessage(e, 'Could not edit message.'));
    }
  }

  void _startEdit(GroupMessage m) {
    setState(() {
      _replyTo = null;
      _pendingImagePath = null;
      _editingMessage = m;
      _input.text = m.message;
      _input.selection = TextSelection.fromPosition(TextPosition(offset: _input.text.length));
    });
  }

  void _cancelEdit() {
    _input.clear();
    setState(() => _editingMessage = null);
  }

  Future<void> _deleteMessage(GroupMessage m, {required bool isMe}) async {
    if (m.pending || m.id <= 0) return;

    if (isMe) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        backgroundColor: context.tg.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TgSheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Delete message', style: tgStyle(18, w: FontWeight.w600)),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined, color: kDanger),
                title: Text('Delete for everyone', style: tgStyle(15.5, color: kDanger)),
                subtitle: Text('Remove for both you and ${widget.peer.name}', style: tgStyle(12.5, color: ctx.tg.sub)),
                onTap: () => Navigator.pop(ctx, 'everyone'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text('Delete for me', style: tgStyle(15.5)),
                subtitle: Text('Only hides from your chat history', style: tgStyle(12.5, color: ctx.tg.sub)),
                onTap: () => Navigator.pop(ctx, 'me'),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      await _performDelete(m, forEveryone: choice == 'everyone');
    } else {
      final ok = await confirmTg(
        context,
        title: 'Delete message',
        message: 'Remove this message from your chat history?',
        confirmLabel: 'Delete for me',
        danger: true,
      );
      if (ok && mounted) {
        await _performDelete(m, forEveryone: false);
      }
    }
  }

  Future<void> _performDelete(GroupMessage m, {required bool forEveryone}) async {
    final prev = _messages;
    if (_editingMessage?.id == m.id) _cancelEdit();
    setState(() => _messages = _messages.where((item) => item.id != m.id).toList());
    try {
      await _chat.deleteDmMessage(context.read<ApiService>(), messageId: m.id, forEveryone: forEveryone);
      if (mounted) showTgSnack(context, forEveryone ? 'Deleted for everyone' : 'Deleted for you');
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages = prev);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  void _setReactions(int id, List<MessageReaction> reactions) {
    setState(() {
      _messages = [for (final x in _messages) x.id == id ? x.copyWith(reactions: reactions) : x];
    });
  }

  /// Sets my reaction; the same emoji again removes it. Updates right away, then confirms with the server.
  Future<void> _react(GroupMessage m, String emoji) async {
    if (m.pending || m.id <= 0) return;
    final api = context.read<ApiService>();
    final current = _messages.firstWhere((x) => x.id == m.id, orElse: () => m).reactions;
    _setReactions(
      m.id,
      MessageReaction.toggled(current, emoji, myId: ApiService.currentUid ?? '', myName: _myName),
    );
    try {
      final saved = await _chat.react(api, isDm: true, messageId: m.id, emoji: emoji);
      if (mounted) _setReactions(m.id, saved);
    } catch (e) {
      if (!mounted) return;
      _setReactions(m.id, current);
      showTgSnack(context, apiErrorMessage(e, 'Could not react. Try again.'));
    }
  }

  void _showReactions(GroupMessage m) {
    final mine = m.reactions.where((r) => r.mine).map((r) => r.emoji).firstOrNull;
    showReactionsSheet(
      context,
      reactions: m.reactions,
      myUid: ApiService.currentUid ?? '',
      onRemoveMine: () {
        if (mine != null) _react(m, mine);
      },
    );
  }

  void _showMessageMenu(GroupMessage m, bool isMe) {
    if (m.pending) return;
    HapticFeedback.mediumImpact();
    final myEmoji = m.reactions.where((r) => r.mine).map((r) => r.emoji).firstOrNull;
    showTgActions(
      context,
      title: m.message.isNotEmpty ? m.message : 'Photo',
      header: (ctx) => TgReactionBar(
        selected: myEmoji,
        onPick: (e) {
          Navigator.pop(ctx);
          _react(m, e);
        },
      ),
      actions: [
        TgAction(Icons.reply_rounded, 'Reply', () => _startReply(m)),
        TgAction(Icons.shortcut_rounded, 'Forward', () => _forward([m])),
        TgAction(Icons.check_circle_outline_rounded, 'Select', () => _toggleSelect(m)),
        if (m.message.isNotEmpty)
          TgAction(Icons.copy_outlined, 'Copy text', () async {
            await Clipboard.setData(ClipboardData(text: m.message));
            if (mounted) showTgSnack(context, 'Message copied');
          }),
        if (isMe && m.message.isNotEmpty) TgAction(Icons.edit_outlined, 'Edit message', () => _startEdit(m)),
        TgAction(Icons.delete_outline, 'Delete message', () => _deleteMessage(m, isMe: isMe), danger: true),
      ],
    );
  }

  // ---- Multi-select (Telegram-style): long-press a message, then tap others ----
  final Set<int> _selected = {};
  bool get _selecting => _selected.isNotEmpty;

  List<GroupMessage> get _selectedMessages =>
      _messages.where((m) => _selected.contains(m.id)).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  void _toggleSelect(GroupMessage m) {
    if (!chatMessageSelectable(m)) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selected.remove(m.id)) _selected.add(m.id);
    });
  }

  void _clearSelection() => setState(_selected.clear);

  String _nameOf(GroupMessage m) => m.userId == ApiService.currentUid ? 'You' : widget.peer.name;

  Future<void> _forward(List<GroupMessage> list) async {
    if (list.isEmpty) return;
    final ok = await openForwardPicker(context, dmIds: [for (final m in list) m.id]);
    if (ok && mounted) _clearSelection();
  }

  Future<void> _deleteSelected() async {
    final list = _selectedMessages;
    if (list.isEmpty) return;
    final allMine = list.every((m) => m.userId == ApiService.currentUid);
    final choice = await askDeleteMessages(
      context,
      count: list.length,
      canForEveryone: allMine,
      everyoneSubtitle: 'Remove them for both you and ${widget.peer.name}',
      everyoneNote: 'Some were sent by ${widget.peer.name}, so they can be deleted only for you',
    );
    if (choice == null || !mounted) return;
    final forEveryone = choice == 'everyone';
    final ids = {for (final m in list) m.id};
    final prev = _messages;
    if (ids.contains(_editingMessage?.id)) _cancelEdit();
    setState(() {
      _messages = _messages.where((x) => !ids.contains(x.id)).toList();
      _selected.clear();
    });
    try {
      await _chat.deleteDmMessages(context.read<ApiService>(), ids: ids.toList(), forEveryone: forEveryone);
      if (mounted) {
        final what = ids.length == 1 ? 'Message' : '${ids.length} messages';
        showTgSnack(context, forEveryone ? '$what deleted for everyone' : '$what deleted for you');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages = prev);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _toggleMute() async {
    final next = !_isMuted;
    setState(() => _isMuted = next);
    try {
      final saved = await _chat.setDmMuted(context.read<ApiService>(), peerId: widget.peer.id, muted: next);
      if (!mounted) return;
      setState(() => _isMuted = saved);
      showTgSnack(context, saved ? 'Notifications disabled for ${widget.peer.name}' : 'Notifications enabled');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isMuted = !next);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _clearChat() async {
    final ok = await confirmTg(
      context,
      title: 'Clear chat history',
      message: 'Clear all messages with ${widget.peer.name} for you?',
      confirmLabel: 'Clear',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await _chat.clearDmHistory(context.read<ApiService>(), peerId: widget.peer.id);
      if (!mounted) return;
      setState(() {
        _messages = [];
        _editingMessage = null;
      });
      showTgSnack(context, 'Chat cleared');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _openPartnerInfo() async {
    final res = await Navigator.push<PartnerChatInfoResult>(
      context,
      MaterialPageRoute(
        builder: (_) => PartnerChatInfoScreen(
          peer: widget.peer,
          messages: _messages,
          initialMuted: _isMuted,
        ),
      ),
    );
    if (res != null && mounted) {
      setState(() {
        _isMuted = res.isMuted;
        if (res.cleared) _messages = [];
      });
    }
  }

  void _showChatMenu() {
    final p = widget.peer;
    showTgActions(
      context,
      title: p.name.isNotEmpty ? p.name : 'Partner options',
      actions: [
        TgAction(Icons.person_outline, 'See profile', () => UserProfileSheet.show(context, userId: p.id)),
        TgAction(Icons.perm_media_outlined, 'Media, links & listing', _openPartnerInfo),
        TgAction(
          _isMuted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
          _isMuted ? 'Enable notifications' : 'Disable notifications',
          _toggleMute,
        ),
        TgAction(Icons.search, 'Search messages', () {
          setState(() => _searching = true);
        }),
        TgAction(Icons.cleaning_services_outlined, 'Clear chat history', _clearChat, danger: true),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.peer;
    final myUid = ApiService.currentUid ?? '';
    final presence = _presence;
    final lastSeen = (presence != null && !presence.hidden) ? formatLastSeen(presence) : '';
    final sub = lastSeen.isNotEmpty
        ? lastSeen
        : [
            if (p.exam.isNotEmpty) p.exam,
            if ((p.city ?? '').isNotEmpty) p.city!,
          ].join(' · ');
    final subIsOnline = presence?.online == true && !presence!.hidden;
    final peerTyping = !_typing.isEmpty;

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _clearSelection();
      },
      child: Scaffold(
        appBar: _selecting
            ? ChatSelectionBar(
                count: _selected.length,
                onClose: _clearSelection,
                onCopy: () => copyChatMessages(context, _selectedMessages, _nameOf),
                onDelete: _deleteSelected,
              )
            : AppBar(
                titleSpacing: 0,
                title: _searching
                    ? TextField(
                        controller: _searchCtrl,
                        autofocus: true,
                        style: tgStyle(17, color: context.tg.text),
                        cursorColor: kPrimary,
                        decoration: InputDecoration(
                          hintText: 'Search messages...',
                          hintStyle: tgStyle(16, color: context.tg.hint),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        onChanged: (v) => setState(() => _searchQuery = v.trim()),
                      )
                    : InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: _openPartnerInfo,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              TgAvatar(name: p.name.isNotEmpty ? p.name : '?', size: 40, imageUrl: p.avatarUrl),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            p.name.isNotEmpty ? p.name : 'Student',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: tgStyle(17, w: FontWeight.w500, color: context.tg.text),
                                          ),
                                        ),
                                        if (_isMuted) ...[
                                          const SizedBox(width: 5),
                                          Icon(Icons.notifications_off, size: 15, color: context.tg.sub),
                                        ],
                                      ],
                                    ),
                                    if (peerTyping)
                                      const TypingLabel('typing', key: ValueKey('typing'))
                                    else if (sub.isNotEmpty)
                                      AnimatedSwitcher(
                                        duration: const Duration(milliseconds: 200),
                                        child: Text(
                                          sub,
                                          key: ValueKey(sub),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tgStyle(13, color: subIsOnline ? kPrimary : context.tg.sub),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                actions: _searching
                    ? [
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Close search',
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {
                              _searching = false;
                              _searchQuery = '';
                            });
                          },
                        ),
                      ]
                    : [
                        IconButton(
                          icon: const Icon(Icons.search),
                          tooltip: 'Search messages',
                          onPressed: () => setState(() => _searching = true),
                        ),
                        IconButton(
                          icon: const Icon(Icons.more_vert),
                          tooltip: 'Chat options',
                          onPressed: _showChatMenu,
                        ),
                      ],
              ),
        body: TgChatBackground(
          child: Stack(
            children: [
              Positioned.fill(child: _buildBody(myUid)),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _selecting
                    ? ChatSelectionBottomBar(
                        onReply: _selected.length == 1
                            ? () {
                                final m = _selectedMessages.first;
                                _clearSelection();
                                _startReply(m);
                              }
                            : null,
                        onForward: () => _forward(_selectedMessages),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_editingMessage != null) _buildEditBanner(),
                          if (_replyTo != null && _editingMessage == null)
                            TgReplyBar(
                              reply: _replyTo!,
                              myUid: myUid,
                              onClose: () => setState(() => _replyTo = null),
                            ),
                          if (_pendingImagePath != null)
                            AttachmentPreviewBar(
                              path: _pendingImagePath!,
                              onClear: () => setState(() => _pendingImagePath = null),
                            ),
                          TgChatInput(
                            controller: _input,
                            focusNode: _inputFocus,
                            onSend: _send,
                            canSendEmpty: _pendingImagePath != null,
                            hint: _editingMessage != null
                                ? 'Edit message...'
                                : (_pendingImagePath != null ? 'Add a caption...' : 'Message'),
                            leading: _editingMessage != null
                                ? IconButton(
                                    icon: const Icon(Icons.edit_outlined, color: kPrimary),
                                    onPressed: _cancelEdit,
                                  )
                                : IconButton(
                                    icon: Icon(Icons.attach_file_rounded, color: context.tg.sub),
                                    tooltip: 'Attach photo, video or file',
                                    onPressed: _openAttachMenu,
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

  Widget _buildEditBanner() {
    final c = context.tg;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.divider),
      ),
      child: Row(
        children: [
          Container(
              width: 3, height: 32, decoration: BoxDecoration(color: kPrimary, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Edit message', style: tgStyle(12.5, w: FontWeight.w600, color: kPrimary)),
                Text(
                  _editingMessage!.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tgStyle(13.5, color: c.sub),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 19, color: c.hint),
            onPressed: _cancelEdit,
            tooltip: 'Cancel edit',
          ),
        ],
      ),
    );
  }

  Widget _buildBody(String myUid) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    if (_error != null && _messages.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TgServicePill(title: "Couldn't load chat", message: _error),
          TextButton.icon(
            onPressed: _initChat,
            icon: const Icon(Icons.refresh, color: Colors.white),
            label: Text('Try again', style: tgStyle(15, w: FontWeight.w500, color: Colors.white)),
          ),
        ],
      );
    }
    if (_messages.isEmpty) {
      return TgServicePill(
        title: 'Start chatting with ${widget.peer.name.isNotEmpty ? widget.peer.name : 'your partner'}',
        message: 'Say hi, discuss topics, or share study notes regardless of exam.',
      );
    }

    final visible = _searchQuery.isEmpty
        ? _messages
        : _messages.where((m) => m.message.toLowerCase().contains(_searchQuery.toLowerCase())).toList();

    if (visible.isEmpty) {
      return TgServicePill(
        title: 'No matches for "$_searchQuery"',
        message: 'Try another keyword or clear search.',
      );
    }

    final reversed = visible.reversed.toList();
    final extraBanner =
        (_pendingImagePath != null ? 58.0 : 0.0) + ((_editingMessage != null || _replyTo != null) ? 58.0 : 0.0);
    final bottomInset = 74.0 + extraBanner + MediaQuery.paddingOf(context).bottom;
    return ChatPhotoScope(
      photos: ChatPhotoScope.photosOf(_messages),
      myUid: myUid,
      senderName: (_) => widget.peer.name,
      onReply: _startReply,
      onDelete: (m) => _deleteMessage(m, isMe: m.userId == myUid),
      onShowInChat: (m) => _jumpTo(m.id),
      child: ListView.builder(
        controller: _scroll,
        reverse: true,
        padding: EdgeInsets.fromLTRB(8, 8, 8, bottomInset),
        itemCount: reversed.length,
        findChildIndexCallback: chatRowIndexFinder(reversed),
        itemBuilder: (_, i) {
          final m = reversed[i];
          final newer = i > 0 ? reversed[i - 1] : null;
          final older = i < reversed.length - 1 ? reversed[i + 1] : null;
          final isMe = m.userId == myUid;
          final lastOfRun = newer == null || newer.userId != m.userId;
          final showDate = older == null || !isSameDay(older.createdAt, m.createdAt);

          final row = Column(
            children: [
              if (showDate) TgDatePill(formatDay(m.createdAt)),
              ChatSelectableRow(
                selecting: _selecting,
                selected: _selected.contains(m.id),
                selectable: chatMessageSelectable(m),
                onToggle: () => _toggleSelect(m),
                child: Column(children: [
                  TgSwipeToReply(
                    onReply: _selecting || m.pending || m.id <= 0 ? null : () => _startReply(m),
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      // Telegram: tap opens the menu (reactions, reply, forward…), long-press starts selecting.
                      onTap: () => _showMessageMenu(m, isMe),
                      onLongPress: chatMessageSelectable(m) ? () => _toggleSelect(m) : () => _showMessageMenu(m, isMe),
                      child: TgBubble(
                        forwardedFrom: m.forwardedFrom,
                        text: m.message,
                        isMe: isMe,
                        time: m.createdAt,
                        pending: m.pending,
                        edited: m.edited,
                        tail: lastOfRun,
                        onLinkTap: (url) => openChatLink(context, url),
                        media: chatMessageMedia(m, isMe: isMe),
                        replyTo: m.replyTo,
                        myUid: myUid,
                        highlighted: _highlightId == m.id,
                        onReplyTap: m.replyTo != null ? () => _jumpTo(m.replyTo!.id) : null,
                        status: isMe ? (_receipts ?? const ChatReceipts()).statusOf(m) : null,
                      ),
                    ),
                  ),
                  if (m.reactions.isNotEmpty)
                    Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Transform.translate(
                        offset: const Offset(0, -7),
                        child: Padding(
                          padding: EdgeInsets.only(left: isMe ? 0 : 10, right: isMe ? 10 : 0),
                          child: TgReactionsPill(reactions: m.reactions, onTap: () => _showReactions(m)),
                        ),
                      ),
                    ),
                ]),
              ),
            ],
          );
          return ChatAnchor(key: ValueKey<int>(m.id), anchors: _anchors, id: m.id, child: row);
        },
      ),
    );
  }

  @override
  void dispose() {
    final key = 'dm_${widget.peer.id}';
    if (NotificationService.activeChatKey == key) {
      NotificationService.activeChatKey = null;
    }
    _pollTimer?.cancel();
    _fcmSub?.cancel();
    _typingOut.dispose();
    _typing.dispose();
    _input.removeListener(_onInputChanged);
    _lifecycle?.dispose();
    _input.dispose();
    _searchCtrl.dispose();
    _scroll.dispose();
    _inputFocus.dispose();
    _highlightTimer?.cancel();
    super.dispose();
  }
}
