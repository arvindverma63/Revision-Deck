import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../../services/chat_service.dart';
import '../../services/api_service.dart';
import '../../models/group_model.dart';
import '../../models/group_message_model.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';

class GroupChatScreen extends StatefulWidget {
  final GroupModel group;

  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _input = TextEditingController();
  final _chat = ChatService();

  List<GroupMessage> _messages = [];
  bool _loading = true;
  bool _syncing = false;
  bool _fcmEnabled = false;
  String? _error;
  String _myName = 'Student';
  int _tempId = -1;

  StreamSubscription<GroupMessage>? _fcmSub;
  Timer? _pollTimer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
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
    setState(() {
      _loading = true;
      _error = null;
    });

    await _chat.subscribeToGroup(widget.group.id);
    _fcmSub ??= _chat.realtimeStream(widget.group.id).listen(_onRealtimeMessage);

    try {
      final res = await _chat.fetchMessages(api, widget.group.id);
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
    // With FCM active, push handles realtime delivery and polling acts as a light 30s safety net.
    final interval = Duration(seconds: _fcmEnabled ? 30 : 4);
    _pollTimer = Timer.periodic(interval, (_) => _syncNew());
  }

  void _onRealtimeMessage(GroupMessage msg) {
    if (!mounted) return;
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
      final res = await _chat.fetchMessages(
        context.read<ApiService>(),
        widget.group.id,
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
      // Ignore background sync errors; next FCM push or poll will retry.
    } finally {
      _syncing = false;
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final uid = ApiService.currentUid;
    if (text.isEmpty || uid == null) return;

    final pendingId = _tempId--;
    final pendingMsg = GroupMessage(
      id: pendingId,
      groupId: widget.group.id,
      userId: uid,
      userName: _myName,
      message: text,
      createdAt: DateTime.now(),
      pending: true,
    );

    _input.clear();
    setState(() {
      _messages = [..._messages, pendingMsg];
    });

    try {
      final saved = await _chat.sendMessage(
        context.read<ApiService>(),
        groupId: widget.group.id,
        userName: _myName,
        message: text,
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
      });
      _input.text = text;
      showTgSnack(context, apiErrorMessage(e, 'Message not sent. Check your connection and try again.'));
    }
  }

  Future<void> _checkIn() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CheckInSheet(groupId: widget.group.id),
    );
    if (done == true && mounted) showTgSnack(context, 'Checked in. Keep the streak going!');
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final myUid = ApiService.currentUid ?? '';
    final subtitle = [
      '${g.memberCount} ${g.memberCount == 1 ? 'member' : 'members'}',
      if (g.streak > 0) '${g.streak}-day streak',
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            TgAvatar(name: g.name, size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tgStyle(17, w: FontWeight.w500, color: Colors.white)),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tgStyle(13, color: Colors.white.withValues(alpha: 0.75))),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.local_fire_department_outlined),
            tooltip: 'Daily check-in',
            onPressed: _checkIn,
          ),
        ],
      ),
      body: TgChatBackground(
        child: Column(
          children: [
            Expanded(child: _buildBody(myUid)),
            TgChatInput(controller: _input, onSend: _send),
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
        message: 'Say hello to start the conversation.',
      );
    }
    return _MessageList(messages: _messages, myUid: myUid);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _fcmSub?.cancel();
    _lifecycle?.dispose();
    _input.dispose();
    super.dispose();
  }
}

class _MessageList extends StatelessWidget {
  final List<GroupMessage> messages;
  final String myUid;
  const _MessageList({required this.messages, required this.myUid});

  @override
  Widget build(BuildContext context) {
    // Newest first, because the list is reversed so it stays anchored to the bottom.
    final reversed = messages.reversed.toList();
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      itemCount: reversed.length,
      itemBuilder: (_, i) {
        final m = reversed[i];
        final newer = i > 0 ? reversed[i - 1] : null;
        final older = i < reversed.length - 1 ? reversed[i + 1] : null;
        final isMe = m.userId == myUid;
        final time = m.createdAt;
        final firstOfRun = older == null ||
            older.userId != m.userId ||
            !isSameDay(older.createdAt, time);
        final lastOfRun = newer == null || newer.userId != m.userId;
        final showDate = older == null || !isSameDay(older.createdAt, time);

        return Column(
          children: [
            if (showDate) TgDatePill(formatDay(time)),
            TgBubble(
              text: m.message,
              isMe: isMe,
              senderName: !isMe && firstOfRun ? m.userName : null,
              time: time,
              pending: m.pending,
              tail: lastOfRun,
              showAvatarSpace: true,
              avatar: TgAvatar(name: m.userName, size: 34),
            ),
          ],
        );
      },
    );
  }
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
              Text('Share what you studied today to grow your streak.', style: tgStyle(14, color: kSub)),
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
                    labelStyle: tgStyle(14, w: FontWeight.w500, color: sel ? Colors.white : kText),
                    selectedColor: kPrimary,
                    backgroundColor: kBg,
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
