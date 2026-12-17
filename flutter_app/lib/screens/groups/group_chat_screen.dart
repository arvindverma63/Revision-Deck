import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../services/chat_service.dart';
import '../../services/api_service.dart';
import '../../services/notification_service.dart';
import '../../utils/image_presets.dart';
import '../../models/group_model.dart';
import '../../models/group_message_model.dart';
import '../../app_theme.dart';
import '../../widgets/group_leaderboard_sheet.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/group_poll_widgets.dart';
import '../../widgets/user_profile_sheet.dart';
import '../../widgets/chat_media_widgets.dart';
import '../../widgets/chat_typing.dart';
import '../media/media_send.dart';
import '../../widgets/chat_photo_viewer.dart';
import '../../widgets/chat_selection.dart';
import 'group_info_screen.dart';

class GroupChatScreen extends StatefulWidget {
  final GroupModel group;

  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _input = TextEditingController();
  final _picker = ImagePicker();
  final _chat = ChatService();

  List<GroupMessage> _messages = [];
  final Set<int> _votingPollIds = {};
  late GroupModel _group = widget.group;
  bool _loading = true;
  bool _syncing = false;
  bool _fcmEnabled = false;
  ChatReceipts? _receipts;
  int _onlineCount = 0;
  String? _error;
  String? _pendingImagePath;
  String _myName = 'Student';
  int _tempId = -1;

  // Replies
  final _scroll = ScrollController();
  final _inputFocus = FocusNode();
  final _anchors = ChatAnchors();
  MessageReply? _replyTo;
  int? _highlightId;
  Timer? _highlightTimer;

  // Edit, search, typing and who's online
  GroupMessage? _editingMessage;
  final _searchCtrl = TextEditingController();
  bool _searching = false;
  String _searchQuery = '';
  final _typing = TypingWatcher();
  late final TypingSender _typingOut;
  String _lastInput = '';
  List<String> _onlineNames = const [];

  bool get _isGroupAdmin => _group.creatorId.isNotEmpty && _group.creatorId == ApiService.currentUid;

  void _onInputChanged() {
    final text = _input.text;
    if (text == _lastInput) return; // cursor moves also notify
    _lastInput = text;
    if (_editingMessage == null) _typingOut.onChanged(text);
  }

  void _startEdit(GroupMessage m) {
    setState(() {
      _replyTo = null;
      _pendingImagePath = null;
      _editingMessage = m;
      _input.text = m.message;
      _input.selection = TextSelection.fromPosition(TextPosition(offset: _input.text.length));
    });
    _inputFocus.requestFocus();
  }

  void _cancelEdit() {
    _input.clear();
    setState(() => _editingMessage = null);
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
      _messages = [for (final m in _messages) m.id == target.id ? m.copyWith(message: newText, edited: true) : m];
    });
    try {
      final saved = await _chat.editGroupMessage(api, messageId: target.id, message: newText);
      if (!mounted) return;
      setState(() {
        _messages = [
          for (final m in _messages) m.id == saved.id ? m.copyWith(message: saved.message, edited: true) : m,
        ];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages = [for (final m in _messages) m.id == target.id ? target : m]);
      showTgSnack(context, apiErrorMessage(e, 'Could not edit message.'));
    }
  }

  Future<void> _deleteMessage(GroupMessage m) async {
    if (m.pending || m.id <= 0) return;
    final isMe = m.userId == ApiService.currentUid;
    final canForEveryone = (isMe || _isGroupAdmin) && m.poll == null;
    String? choice;
    if (canForEveryone) {
      choice = await showModalBottomSheet<String>(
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
                child: Text('Delete message', style: tgStyle(18, w: FontWeight.w600)),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.delete_forever_outlined, color: kDanger),
              title: Text('Delete for everyone', style: tgStyle(15.5, color: kDanger)),
              subtitle: Text(isMe ? 'Remove it for all group members' : 'As group admin, remove it for all members',
                  style: tgStyle(12.5, color: ctx.tg.sub)),
              onTap: () => Navigator.pop(ctx, 'everyone'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text('Delete for me', style: tgStyle(15.5)),
              subtitle: Text('Only hides it in your chat', style: tgStyle(12.5, color: ctx.tg.sub)),
              onTap: () => Navigator.pop(ctx, 'me'),
            ),
            const SizedBox(height: 6),
          ]),
        ),
      );
    } else {
      final ok = await confirmTg(
        context,
        title: 'Delete message',
        message: 'Remove this message from your chat?',
        confirmLabel: 'Delete for me',
        danger: true,
      );
      if (ok) choice = 'me';
    }
    if (choice == null || !mounted) return;
    final forEveryone = choice == 'everyone';
    final prev = _messages;
    if (_editingMessage?.id == m.id) _cancelEdit();
    setState(() => _messages = _messages.where((x) => x.id != m.id).toList());
    try {
      await _chat.deleteGroupMessage(context.read<ApiService>(), messageId: m.id, forEveryone: forEveryone);
      if (mounted) showTgSnack(context, forEveryone ? 'Deleted for everyone' : 'Deleted for you');
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages = prev);
      showTgSnack(context, apiErrorMessage(e));
    }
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

  Future<void> _forward(List<GroupMessage> list) async {
    if (list.isEmpty) return;
    final ok = await openForwardPicker(context, groupIds: [for (final m in list) m.id]);
    if (ok && mounted) _clearSelection();
  }

  Future<void> _deleteSelected() async {
    final list = _selectedMessages;
    if (list.isEmpty) return;
    final myUid = ApiService.currentUid;
    final allMine = list.every((m) => m.userId == myUid);
    final choice = await askDeleteMessages(
      context,
      count: list.length,
      canForEveryone: allMine || _isGroupAdmin,
      everyoneSubtitle: allMine ? 'Remove them for all group members' : 'As group admin, remove them for all members',
      everyoneNote: 'Some were sent by others, so they can be deleted only for you',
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
      await _chat.deleteGroupMessages(context.read<ApiService>(), ids: ids.toList(), forEveryone: forEveryone);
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

  void _startReply(GroupMessage m) {
    if (m.pending || m.id <= 0) return;
    setState(() => _replyTo = MessageReply.of(m));
    _inputFocus.requestFocus();
  }

  Future<void> _jumpTo(int id) async {
    if (!_messages.any((m) => m.id == id)) {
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
      final saved = await _chat.react(api, isDm: false, messageId: m.id, emoji: emoji);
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

  void _showMessageMenu(GroupMessage m) {
    if (m.pending || m.id <= 0) return;
    HapticFeedback.mediumImpact();
    final isMe = m.userId == ApiService.currentUid;
    final myEmoji = m.reactions.where((r) => r.mine).map((r) => r.emoji).firstOrNull;
    showTgActions(
      context,
      title: m.poll?.question ?? (m.message.isNotEmpty ? m.message : 'Photo'),
      header: (ctx) => TgReactionBar(
        selected: myEmoji,
        onPick: (e) {
          Navigator.pop(ctx);
          _react(m, e);
        },
      ),
      actions: [
        TgAction(Icons.reply_rounded, 'Reply', () => _startReply(m)),
        if (m.poll == null) TgAction(Icons.shortcut_rounded, 'Forward', () => _forward([m])),
        if (m.poll == null) TgAction(Icons.check_circle_outline_rounded, 'Select', () => _toggleSelect(m)),
        if (isMe) TgAction(Icons.info_outline, 'Message info', () => showGroupMessageInfo(context, m)),
        if (m.message.isNotEmpty && m.poll == null)
          TgAction(Icons.copy_outlined, 'Copy text', () async {
            await Clipboard.setData(ClipboardData(text: m.message));
            if (mounted) showTgSnack(context, 'Message copied');
          }),
        if (isMe && m.message.isNotEmpty && m.poll == null)
          TgAction(Icons.edit_outlined, 'Edit message', () => _startEdit(m)),
        TgAction(Icons.delete_outline, 'Delete message', () => _deleteMessage(m), danger: true),
      ],
    );
  }

  StreamSubscription<Map<String, dynamic>>? _fcmSub;
  Timer? _pollTimer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    NotificationService.activeChatKey = 'group_${widget.group.id}';
    NotificationService.instance.clearGroupsUnread();
    _loadName();
    _initChat();
    _lifecycle = AppLifecycleListener(onResume: _syncNew, onPause: () => _typingOut.stop());
    _typingOut = TypingSender(context.read<ApiService>(), {'kind': 'group', 'group_id': widget.group.id});
    _input.addListener(_onInputChanged);
    _typing.addListener(() {
      if (mounted) setState(() {});
    });
  }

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

  List<int> get _recentPollIds {
    final ids = <int>[];
    for (final m in _messages.reversed) {
      final pid = m.poll?.id;
      if (pid != null && pid > 0) {
        ids.add(pid);
        if (ids.length >= 15) break;
      }
    }
    return ids;
  }

  Future<void> _initChat() async {
    final api = context.read<ApiService>();
    setState(() {
      _loading = true;
      _error = null;
    });

    // Saved messages show instantly (and offline) while the server is asked.
    var showingSaved = false;
    if (_messages.isEmpty) {
      try {
        final saved = await _chat.fetchMessages(api.cacheOnly, widget.group.id);
        if (mounted && _messages.isEmpty && saved.messages.isNotEmpty) {
          setState(() {
            _messages = GroupMessage.applyReactions(saved.messages, saved.reactions, fromId: saved.reactionsFromId);
            _receipts = saved.receipts;
            _loading = false;
          });
          showingSaved = true;
        }
      } catch (_) {}
    }

    await _chat.subscribeToGroup(widget.group.id);
    _fcmSub ??= _chat.realtimeEvents(widget.group.id).listen(_onRealtimeEvent);

    try {
      final res = await _chat.fetchMessages(api, widget.group.id);
      if (!mounted) return;
      setState(() {
        // The server's list replaces saved messages (some may have been deleted); keep unsent ones.
        final base = showingSaved ? _messages.where((m) => m.pending).toList() : _messages;
        _messages = GroupMessage.applyReactions(
          GroupMessage.mergeMessages(base, res.messages),
          res.reactions,
          fromId: res.reactionsFromId,
        );
        _receipts = res.receipts;
        _onlineCount = res.onlineCount;
        _onlineNames = res.onlineNames;
        _fcmEnabled = res.fcmEnabled;
        _loading = false;
        _error = null;
      });
      _typing.fromServer(res.typing);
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

  void _startPollTimer() {
    _pollTimer?.cancel();
    // With FCM active, push handles realtime delivery and polling acts as a light 30s safety net.
    final interval = Duration(seconds: _fcmEnabled ? 30 : 5);
    // Skip while the app is in the background: each request costs a DB connection on shared hosting.
    _pollTimer = Timer.periodic(interval, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) _syncNew();
    });
  }

  void _onRealtimeEvent(Map<String, dynamic> data) {
    if (!mounted) return;
    final type = data['type']?.toString();
    if (type == 'group_receipt' || type == 'chat_reaction') {
      _syncNew();
      return;
    }
    if (type == 'chat_typing') {
      _typing.set('${data['user_id'] ?? ''}', '${data['user_name'] ?? ''}', data['typing'] == '1');
      return;
    }
    if (type == 'group_chat_edit') {
      final id = int.tryParse('${data['message_id'] ?? ''}') ?? 0;
      final text = '${data['message'] ?? ''}';
      if (id > 0) {
        setState(() {
          _messages = [for (final m in _messages) m.id == id ? m.copyWith(message: text, edited: true) : m];
        });
      }
      return;
    }
    if (type == 'group_chat_delete') {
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
    if (type == 'group_chat') _typing.clear('${data['user_id'] ?? ''}');
    if (type == 'group_poll_vote') {
      final pollId = int.tryParse((data['poll_id'] ?? '').toString()) ?? 0;
      if (pollId > 0) _refreshSinglePoll(pollId);
      return;
    }
    final msg = GroupMessage.fromFcmData(data);
    if (msg == null) {
      // Poll/quiz creation payload: fetch full structured poll from MySQL immediately.
      _syncNew();
      return;
    }
    final prevLast = _lastConfirmedId;
    setState(() {
      _messages = GroupMessage.mergeMessages(_messages, [msg]);
    });
    if (prevLast > 0 && msg.id > prevLast + 1) {
      _syncNew();
    }
  }

  Future<void> _refreshSinglePoll(int pollId) async {
    try {
      final updated = await _chat.fetchPoll(context.read<ApiService>(), pollId);
      if (!mounted) return;
      setState(() {
        _messages = GroupMessage.applyUpdatedPolls(_messages, [updated]);
      });
    } catch (_) {}
  }

  Future<void> _syncNew() async {
    if (_loading || _syncing || !mounted) return;
    _syncing = true;
    try {
      final res = await _chat.fetchMessages(
        context.read<ApiService>(),
        widget.group.id,
        afterId: _lastConfirmedId,
        pollIds: _recentPollIds,
      );
      if (!mounted) return;
      final fcmChanged = res.fcmEnabled != _fcmEnabled;
      _typing.fromServer(res.typing);
      var edited = false;
      var base = _messages;
      // Messages deleted by others: anything in the server's latest window that it no longer has.
      if (res.activeIds.isNotEmpty) {
        final active = res.activeIds.toSet();
        final minId = res.activeIds.reduce((a, b) => a < b ? a : b);
        final kept = base.where((m) => m.pending || m.id < minId || active.contains(m.id)).toList();
        if (kept.length != base.length) {
          base = kept;
          edited = true;
        }
      }
      if (res.editedMessages.isNotEmpty) {
        final byId = {for (final m in res.editedMessages) m.id: m};
        base = [
          for (final m in base)
            if (byId[m.id] != null && (byId[m.id]!.message != m.message || !m.edited))
              (() {
                edited = true;
                return m.copyWith(message: byId[m.id]!.message, edited: true);
              })()
            else
              m,
        ];
      }
      for (final m in res.messages) {
        _typing.clear(m.userId);
      }
      var next = GroupMessage.mergeMessages(base, res.messages);
      next = GroupMessage.applyUpdatedPolls(next, res.polls);
      next = GroupMessage.applyReactions(next, res.reactions, fromId: res.reactionsFromId);
      final reactionsChanged = res.messages.isEmpty &&
          res.polls.isEmpty &&
          !identical(GroupMessage.applyReactions(_messages, res.reactions, fromId: res.reactionsFromId), _messages);
      final metaChanged = res.receipts != _receipts ||
          res.onlineCount != _onlineCount ||
          res.onlineNames.join(',') != _onlineNames.join(',');
      if (edited || res.messages.isNotEmpty || res.polls.isNotEmpty || fcmChanged || reactionsChanged || metaChanged) {
        setState(() {
          _messages = next;
          _receipts = res.receipts;
          _onlineCount = res.onlineCount;
          _onlineNames = res.onlineNames;
          _fcmEnabled = res.fcmEnabled;
        });
        if (fcmChanged) _startPollTimer();
      }
    } catch (_) {
      // Ignore background sync errors; next FCM push or poll will retry.
    } finally {
      _syncing = false;
    }
  }

  void _openAttachMenu() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GroupShareSheet(
        onPoll: () => _openPollSheet(initialQuiz: false),
        onQuiz: () => _openPollSheet(initialQuiz: true),
        onGallery: () => _chooseImage(ImageSource.gallery),
        onCamera: () => _chooseImage(ImageSource.camera),
        onVideo: _pickVideo,
        onFile: _pickFile,
      ),
    );
  }

  Future<void> _openPollSheet({required bool initialQuiz}) async {
    final created = await showModalBottomSheet<List<GroupMessage>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CreatePollSheet(
        groupId: widget.group.id,
        groupExam: widget.group.exam,
        userName: _myName,
        initialQuiz: initialQuiz,
      ),
    );
    if (created != null && created.isNotEmpty && mounted) {
      setState(() {
        _messages = GroupMessage.mergeMessages(_messages, created);
      });
    }
  }

  Future<void> _votePoll(GroupPoll poll, int optIndex) async {
    if (_votingPollIds.contains(poll.id)) return;
    if (poll.isQuiz && poll.hasVoted) return;
    setState(() => _votingPollIds.add(poll.id));
    try {
      final updated = await _chat.votePoll(
        context.read<ApiService>(),
        pollId: poll.id,
        optIndex: optIndex,
      );
      if (!mounted) return;
      setState(() {
        _messages = GroupMessage.applyUpdatedPolls(_messages, [updated]);
      });
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _votingPollIds.remove(poll.id));
    }
  }

  Future<void> _chooseImage(ImageSource source) async {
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

  Future<void> _pickVideo() async {
    final p = await pickAndPrepareVideo(context);
    if (p != null && mounted) await _sendMedia(p);
  }

  Future<void> _pickFile() async {
    final p = await pickAndPrepareFile(context);
    if (p != null && mounted) await _sendMedia(p);
  }

  /// Uploads a video/file (shown as a pending bubble with progress), then posts the message.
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
          groupId: widget.group.id,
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
      final saved = await _chat.sendMessage(
        api,
        groupId: widget.group.id,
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
      groupId: widget.group.id,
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
        imageUrl = await _chat.uploadImage(api, groupId: widget.group.id, filePath: imagePath);
      }
      final saved = await _chat.sendMessage(
        api,
        groupId: widget.group.id,
        userName: _myName,
        message: text,
        imageUrl: imageUrl,
        replyToId: reply?.id,
      );
      if (!mounted) return;
      setState(() {
        final withoutTemp = _messages.where((m) => m.id != pendingId).toList();
        // Older servers don't echo reply_to; keep the quote we sent.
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
      showTgSnack(context, apiErrorMessage(e, 'Message not sent. Check your connection and try again.'));
    }
  }

  Future<void> _checkIn() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _CheckInSheet(groupId: widget.group.id),
    );
    if (done == true && mounted) showTgSnack(context, 'Checked in. Keep the streak going!');
  }

  @override
  Widget build(BuildContext context) {
    final g = _group;
    final myUid = ApiService.currentUid ?? '';
    final online = _onlineNames.isEmpty
        ? (_onlineCount > 0 ? '$_onlineCount online' : '')
        : (_onlineCount > _onlineNames.length
            ? '${_onlineNames.join(', ')} +${_onlineCount - _onlineNames.length} online'
            : '${_onlineNames.join(', ')} online');
    final subtitle = [
      '${g.memberCount} ${g.memberCount == 1 ? 'member' : 'members'}',
      if (online.isNotEmpty) online,
      if (online.isEmpty && g.streak > 0) '${g.streak}-day streak',
    ].join(' · ');
    final typingText = _typing.label(group: true);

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
                onCopy: () => copyChatMessages(context, _selectedMessages, (m) => m.userName),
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
                        onTap: () async {
                          final updated = await Navigator.push<GroupModel>(
                            context,
                            MaterialPageRoute(builder: (_) => GroupInfoScreen(group: g)),
                          );
                          if (updated != null && mounted) {
                            setState(() => _group = updated);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              TgAvatar(name: g.name, size: 40, imageUrl: g.avatarUrl),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(g.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tgStyle(16.5, w: FontWeight.w700, color: context.tg.text)),
                                    AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 200),
                                      child: typingText.isNotEmpty
                                          ? TypingLabel(typingText, key: const ValueKey('typing'))
                                          : Text(subtitle,
                                              key: ValueKey(subtitle),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: tgStyle(13, color: online.isNotEmpty ? kPrimary : context.tg.sub)),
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
                          icon: const Icon(Icons.emoji_events_outlined),
                          tooltip: 'Leaderboard & quiz battles',
                          onPressed: () async {
                            final started = await showGroupLeaderboard(context,
                                groupId: widget.group.id, groupName: widget.group.name);
                            if (started) _syncNew();
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.poll_outlined),
                          tooltip: 'New quiz or poll',
                          onPressed: () => _openPollSheet(initialQuiz: true),
                        ),
                        IconButton(
                          icon: const Icon(Icons.local_fire_department_outlined),
                          tooltip: 'Daily check-in',
                          onPressed: _checkIn,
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
                                    tooltip: 'Cancel edit',
                                    onPressed: _cancelEdit,
                                  )
                                : IconButton(
                                    icon: Icon(Icons.add_circle_outline, color: context.tg.sub),
                                    tooltip: 'Share photo, video, file, poll or quiz',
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

  Widget _buildBody(String myUid) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    if (_error != null && _messages.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TgServicePill(title: "Couldn't load messages", message: _error),
          TextButton.icon(
            onPressed: _initChat,
            icon: const Icon(Icons.refresh, color: Colors.white),
            label: Text('Try again', style: tgStyle(15, w: FontWeight.w500, color: Colors.white)),
          ),
        ],
      );
    }
    if (_messages.isEmpty) {
      return const TgServicePill(
        title: 'No messages here yet',
        message: 'Say hello, or tap + to share a photo, poll or AI quiz.',
      );
    }
    final visible = _searchQuery.isEmpty
        ? _messages
        : _messages
            .where((m) =>
                m.message.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                m.userName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                (m.poll?.question.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false))
            .toList();
    if (visible.isEmpty) {
      return TgServicePill(title: 'No matches for "$_searchQuery"', message: 'Try another keyword or clear search.');
    }
    return ChatPhotoScope(
      photos: ChatPhotoScope.photosOf(_messages),
      myUid: myUid,
      senderName: (m) => m.userName,
      onReply: _startReply,
      onDelete: _deleteMessage,
      onShowInChat: (m) => _jumpTo(m.id),
      child: _MessageList(
        messages: visible,
        myUid: myUid,
        votingPollIds: _votingPollIds,
        onVotePoll: _votePoll,
        controller: _scroll,
        anchors: _anchors,
        highlightId: _highlightId,
        onReply: _startReply,
        onMenu: _showMessageMenu,
        onQuoteTap: _jumpTo,
        receipts: _receipts,
        onReactionsTap: _showReactions,
        selected: _selected,
        onSelect: _toggleSelect,
        bottomInset: 74 +
            (_pendingImagePath != null ? 58 : 0) +
            ((_replyTo != null || _editingMessage != null) ? 58 : 0) +
            MediaQuery.paddingOf(context).bottom,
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
      child: Row(children: [
        Container(
            width: 3, height: 32, decoration: BoxDecoration(color: kPrimary, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Edit message', style: tgStyle(12.5, w: FontWeight.w600, color: kPrimary)),
            Text(_editingMessage!.message,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(13.5, color: c.sub)),
          ]),
        ),
        IconButton(icon: Icon(Icons.close, size: 19, color: c.hint), onPressed: _cancelEdit, tooltip: 'Cancel edit'),
      ]),
    );
  }

  @override
  void dispose() {
    final key = 'group_${widget.group.id}';
    if (NotificationService.activeChatKey == key) {
      NotificationService.activeChatKey = null;
    }
    _pollTimer?.cancel();
    _fcmSub?.cancel();
    _lifecycle?.dispose();
    _typingOut.dispose();
    _typing.dispose();
    _searchCtrl.dispose();
    _input.removeListener(_onInputChanged);
    _input.dispose();
    _scroll.dispose();
    _inputFocus.dispose();
    _highlightTimer?.cancel();
    super.dispose();
  }
}

class _MessageList extends StatelessWidget {
  final List<GroupMessage> messages;
  final String myUid;
  final Set<int> votingPollIds;
  final void Function(GroupPoll poll, int optIndex) onVotePoll;
  final double bottomInset;
  final ScrollController controller;
  final ChatAnchors anchors;
  final int? highlightId;
  final ValueChanged<GroupMessage> onReply;
  final ValueChanged<GroupMessage> onMenu;
  final ValueChanged<int> onQuoteTap;
  final ChatReceipts? receipts;
  final ValueChanged<GroupMessage> onReactionsTap;
  final Set<int> selected;
  final ValueChanged<GroupMessage> onSelect;

  const _MessageList({
    required this.messages,
    required this.myUid,
    required this.votingPollIds,
    required this.onVotePoll,
    required this.controller,
    required this.anchors,
    required this.onReply,
    required this.onMenu,
    required this.onQuoteTap,
    required this.onReactionsTap,
    this.selected = const {},
    required this.onSelect,
    this.receipts,
    this.highlightId,
    this.bottomInset = 74,
  });

  @override
  Widget build(BuildContext context) {
    // Newest first, because the list is reversed so it stays anchored to the bottom.
    final reversed = messages.reversed.toList();
    return ListView.builder(
      controller: controller,
      reverse: true,
      padding: EdgeInsets.fromLTRB(8, 8, 8, bottomInset),
      itemCount: reversed.length,
      findChildIndexCallback: chatRowIndexFinder(reversed),
      itemBuilder: (_, i) {
        final m = reversed[i];
        final newer = i > 0 ? reversed[i - 1] : null;
        final older = i < reversed.length - 1 ? reversed[i + 1] : null;
        final isMe = m.userId == myUid;
        final time = m.createdAt;
        final firstOfRun = older == null || older.userId != m.userId || !isSameDay(older.createdAt, time);
        final lastOfRun = newer == null || newer.userId != m.userId;
        final showDate = older == null || !isSameDay(older.createdAt, time);

        final Widget bubble;
        if (m.poll != null) {
          bubble = GroupPollBubble(
            poll: m.poll!,
            isMe: isMe,
            senderName: !isMe && firstOfRun ? m.userName : null,
            time: time,
            tail: lastOfRun,
            showAvatarSpace: true,
            avatar: TgAvatar(
              name: m.userName,
              size: 34,
              imageUrl: m.userAvatar,
              onTap: isMe ? null : () => UserProfileSheet.show(context, userId: m.userId),
            ),
            voting: votingPollIds.contains(m.poll!.id),
            onVote: (idx) => onVotePoll(m.poll!, idx),
          );
        } else {
          bubble = TgBubble(
            text: m.message,
            isMe: isMe,
            senderName: !isMe && firstOfRun ? m.userName : null,
            forwardedFrom: m.forwardedFrom,
            time: time,
            pending: m.pending,
            edited: m.edited,
            tail: lastOfRun,
            showAvatarSpace: true,
            avatar: TgAvatar(
              name: m.userName,
              size: 34,
              imageUrl: m.userAvatar,
              onTap: isMe ? null : () => UserProfileSheet.show(context, userId: m.userId),
            ),
            onLinkTap: (url) => openChatLink(context, url),
            media: chatMessageMedia(m, isMe: isMe),
            replyTo: m.replyTo,
            myUid: myUid,
            highlighted: highlightId == m.id,
            onReplyTap: m.replyTo != null ? () => onQuoteTap(m.replyTo!.id) : null,
            status: isMe ? (receipts ?? const ChatReceipts()).statusOf(m) : null,
          );
        }

        final selecting = selected.isNotEmpty;
        final row = Column(
          children: [
            if (showDate) TgDatePill(formatDay(time)),
            ChatSelectableRow(
              selecting: selecting,
              selected: selected.contains(m.id),
              selectable: chatMessageSelectable(m),
              onToggle: () => onSelect(m),
              child: Column(children: [
                TgSwipeToReply(
                  onReply: selecting || m.pending || m.id <= 0 ? null : () => onReply(m),
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    // Telegram: tap opens the menu (reactions, reply, forward…), long-press starts selecting.
                    onTap: () => onMenu(m),
                    onLongPress: chatMessageSelectable(m) ? () => onSelect(m) : () => onMenu(m),
                    child: bubble,
                  ),
                ),
                if (m.reactions.isNotEmpty)
                  Align(
                    alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: Transform.translate(
                      offset: const Offset(0, -7),
                      child: Padding(
                        // Incoming bubbles sit after the 34 px avatar column + 6 px gap.
                        padding: EdgeInsets.only(left: isMe ? 0 : 50, right: isMe ? 10 : 0),
                        child: TgReactionsPill(reactions: m.reactions, onTap: () => onReactionsTap(m)),
                      ),
                    ),
                  ),
              ]),
            ),
          ],
        );
        return ChatAnchor(key: ValueKey<int>(m.id), anchors: anchors, id: m.id, child: row);
      },
    );
  }
}

/// WhatsApp-style "Message info": who has read my group message, who has only received it, and who hasn't yet.
Future<void> showGroupMessageInfo(BuildContext context, GroupMessage m) {
  final future = ChatService().groupMessageInfo(context.read<ApiService>(), m.id);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TgSheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
              child: Text('Message info', style: tgStyle(17, w: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                m.poll?.question ?? (m.message.isNotEmpty ? m.message : 'Photo'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tgStyle(14, color: ctx.tg.sub),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: FutureBuilder(
                future: future,
                builder: (ctx, snap) {
                  if (snap.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: TgInlineError(apiErrorMessage(snap.error!)),
                    );
                  }
                  if (!snap.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final info = snap.data!;
                  Widget section(
                    String title,
                    MessageStatus status,
                    List<({String id, String name, String? avatarUrl, DateTime? at})> people,
                  ) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                          child: Row(
                            children: [
                              TgTicks(status: status, size: 18),
                              const SizedBox(width: 8),
                              Text('$title · ${people.length}',
                                  style: tgStyle(13.5, w: FontWeight.w700, color: ctx.tg.sub)),
                            ],
                          ),
                        ),
                        if (people.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
                            child: Text('No one yet', style: tgStyle(14, color: ctx.tg.hint)),
                          ),
                        for (final p in people)
                          ListTile(
                            dense: true,
                            leading: TgAvatar(name: p.name, imageUrl: p.avatarUrl, size: 36),
                            title: Text(p.name, style: tgStyle(15, w: FontWeight.w500)),
                            trailing: p.at != null
                                ? Text(
                                    isSameDay(p.at!, DateTime.now())
                                        ? formatTime(p.at!)
                                        : '${formatDay(p.at!)}, ${formatTime(p.at!)}',
                                    style: tgStyle(12.5, color: ctx.tg.sub),
                                  )
                                : null,
                          ),
                      ],
                    );
                  }

                  return ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 12),
                    children: [
                      section('Read by', MessageStatus.read, info.read),
                      section('Delivered to', MessageStatus.delivered, info.delivered),
                      if (info.pending.isNotEmpty) section('Not delivered yet', MessageStatus.sent, info.pending),
                    ],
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

class _CheckInSheet extends StatefulWidget {
  final int groupId;
  const _CheckInSheet({required this.groupId});

  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<_CheckInSheet> {
  final _note = TextEditingController();
  int _hours = 2;
  bool _saving = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<ApiService>().post('/groups/checkin', {
        'group_id': widget.groupId,
        'content': _note.text.trim(),
        'hours_studied': _hours,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TgSheetHandle(),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.local_fire_department, color: kWarning),
                const SizedBox(width: 8),
                Text('Daily check-in', style: tgStyle(19, w: FontWeight.w500)),
              ]),
              const SizedBox(height: 4),
              Text('Share what you studied today to grow your streak.', style: tgStyle(14, color: context.tg.sub)),
              const SizedBox(height: 14),
              Text('Hours studied', style: tgStyle(14, w: FontWeight.w500, color: kPrimary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [1, 2, 3, 4, 6, 8].map((h) {
                  final sel = h == _hours;
                  return ChoiceChip(
                    label: Text('${h}h'),
                    selected: sel,
                    showCheckmark: false,
                    labelStyle: tgStyle(14, w: FontWeight.w500, color: sel ? Colors.white : context.tg.text),
                    selectedColor: kPrimary,
                    backgroundColor: context.tg.bg,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onSelected: (_) => setState(() => _hours = h),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextField(
                  controller: _note,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  style: tgStyle(16),
                  decoration: InputDecoration(
                    labelText: 'What did you study? (optional)',
                    errorText: _error,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  TextButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Check in'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }
}
