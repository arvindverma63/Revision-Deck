import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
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
import '../groups/group_info_screen.dart' show openChatLink;

/// 1-on-1 Telegram-style direct chat between any two study partners.
class DirectChatScreen extends StatefulWidget {
  final UserModel peer;

  const DirectChatScreen({super.key, required this.peer});

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _input = TextEditingController();
  final _picker = ImagePicker();
  final _chat = ChatService();

  List<GroupMessage> _messages = [];
  bool _loading = true;
  bool _syncing = false;
  bool _fcmEnabled = false;
  String? _error;
  String? _pendingImagePath;
  String _myName = 'Student';
  int _tempId = -1;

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
    _lifecycle = AppLifecycleListener(onResume: _syncNew);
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

  Future<void> _initChat() async {
    final api = context.read<ApiService>();
    final myUid = ApiService.currentUid ?? '';
    setState(() {
      _loading = true;
      _error = null;
    });

    if (myUid.isNotEmpty) {
      await _chat.subscribeToDm(myUid, widget.peer.id);
      _fcmSub ??= _chat.dmRealtimeEvents(myUid, widget.peer.id).listen(_onRealtime);
    }

    try {
      final res = await _chat.fetchDmMessages(api, widget.peer.id);
      if (!mounted) return;
      setState(() {
        _messages = GroupMessage.mergeMessages(_messages, res.messages);
        _fcmEnabled = res.fcmEnabled;
        _loading = false;
        _error = null;
      });
      _startPollTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  void _startPollTimer() {
    _pollTimer?.cancel();
    final interval = Duration(seconds: _fcmEnabled ? 20 : 4);
    _pollTimer = Timer.periodic(interval, (_) => _syncNew());
  }

  void _onRealtime(Map<String, dynamic> data) {
    if (!mounted) return;
    final msg = GroupMessage.fromDmFcmData(data);
    if (msg == null) {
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
      if (res.messages.isNotEmpty || fcmChanged) {
        setState(() {
          _messages = GroupMessage.mergeMessages(_messages, res.messages);
          _fcmEnabled = res.fcmEnabled;
        });
        if (fcmChanged) _startPollTimer();
      }
    } catch (_) {
    } finally {
      _syncing = false;
    }
  }

  Future<void> _choosePhoto() async {
    ImageSource? source;
    await showTgActions(
      context,
      title: 'Send photo',
      actions: [
        TgAction(Icons.photo_library_outlined, 'Choose from gallery', () => source = ImageSource.gallery),
        TgAction(Icons.photo_camera_outlined, 'Take a photo', () => source = ImageSource.camera),
      ],
    );
    if (source == null || !mounted) return;
    try {
      final file = await pickOptimizedImage(_picker, source!, ImageUploadUse.chat);
      if (file != null && mounted) {
        setState(() => _pendingImagePath = file.path);
      }
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not open image picker.');
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final imagePath = _pendingImagePath;
    final uid = ApiService.currentUid;
    if ((text.isEmpty && imagePath == null) || uid == null) return;

    final api = context.read<ApiService>();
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
    );

    _input.clear();
    setState(() {
      _pendingImagePath = null;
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
      );
      if (!mounted) return;
      setState(() {
        final withoutTemp = _messages.where((m) => m.id != pendingId).toList();
        _messages = GroupMessage.mergeMessages(withoutTemp, [saved]);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((m) => m.id != pendingId).toList();
        if (imagePath != null && _pendingImagePath == null) _pendingImagePath = imagePath;
      });
      if (_input.text.isEmpty && text.isNotEmpty) _input.text = text;
      showTgSnack(context, apiErrorMessage(e, 'Message not sent. Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.peer;
    final myUid = ApiService.currentUid ?? '';
    final sub = [
      if (p.exam.isNotEmpty) p.exam,
      if ((p.city ?? '').isNotEmpty) p.city!,
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => UserProfileSheet.show(context, userId: p.id),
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
                      Text(
                        p.name.isNotEmpty ? p.name : 'Student',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tgStyle(17, w: FontWeight.w500, color: Colors.white),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tgStyle(13, color: Colors.white.withValues(alpha: 0.75)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TgChatBackground(
        child: Stack(
          children: [
            Positioned.fill(child: _buildBody(myUid)),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_pendingImagePath != null)
                    AttachmentPreviewBar(
                      path: _pendingImagePath!,
                      onClear: () => setState(() => _pendingImagePath = null),
                    ),
                  TgChatInput(
                    controller: _input,
                    onSend: _send,
                    canSendEmpty: _pendingImagePath != null,
                    hint: _pendingImagePath != null ? 'Add a caption...' : 'Message',
                    leading: IconButton(
                      icon: Icon(Icons.photo_outlined, color: context.tg.sub),
                      tooltip: 'Send photo',
                      onPressed: _choosePhoto,
                    ),
                  ),
                ],
              ),
            ),
          ],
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

    final reversed = _messages.reversed.toList();
    final bottomInset = (_pendingImagePath != null ? 132.0 : 74.0) + MediaQuery.paddingOf(context).bottom;
    return ListView.builder(
      reverse: true,
      padding: EdgeInsets.fromLTRB(8, 8, 8, bottomInset),
      itemCount: reversed.length,
      itemBuilder: (_, i) {
        final m = reversed[i];
        final newer = i > 0 ? reversed[i - 1] : null;
        final older = i < reversed.length - 1 ? reversed[i + 1] : null;
        final isMe = m.userId == myUid;
        final lastOfRun = newer == null || newer.userId != m.userId;
        final showDate = older == null || !isSameDay(older.createdAt, m.createdAt);

        return Column(
          children: [
            if (showDate) TgDatePill(formatDay(m.createdAt)),
            TgBubble(
              text: m.message,
              isMe: isMe,
              time: m.createdAt,
              pending: m.pending,
              tail: lastOfRun,
              onLinkTap: (url) => openChatLink(context, url),
              media: (m.imageUrl != null || m.localImagePath != null)
                  ? ChatBubbleImage(imageUrl: m.imageUrl, localPath: m.localImagePath)
                  : null,
            ),
          ],
        );
      },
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
    _lifecycle?.dispose();
    _input.dispose();
    super.dispose();
  }
}
