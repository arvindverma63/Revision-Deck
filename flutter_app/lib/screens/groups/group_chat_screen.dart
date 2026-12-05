import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../../services/chat_service.dart';
import '../../services/api_service.dart';
import '../../models/group_model.dart';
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
  late final String _firestoreId = (widget.group.firestoreId ?? '').trim().isNotEmpty
      ? widget.group.firestoreId!.trim()
      : widget.group.id.toString();
  late final Stream<QuerySnapshot> _messages = _chat.getMessages(_firestoreId);
  String _myName = 'Student';

  @override
  void initState() {
    super.initState();
    _loadName();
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

  Future<void> _send() async {
    final text = _input.text.trim();
    final uid = ApiService.currentUid;
    if (text.isEmpty || uid == null) return;
    _input.clear();
    try {
      await _chat.sendMessage(groupId: _firestoreId, userId: uid, userName: _myName, message: text);
    } catch (_) {
      if (!mounted) return;
      _input.text = text;
      showTgSnack(context, "Message not sent. Check your connection and try again.");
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
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _messages,
                builder: (_, snap) {
                  if (snap.hasError) {
                    return const TgServicePill(
                      title: "Couldn't load messages",
                      message: 'Check your connection and reopen the chat.',
                    );
                  }
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  }
                  final docs = snap.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return const TgServicePill(
                      title: 'No messages here yet',
                      message: 'Say hello to start the conversation.',
                    );
                  }
                  return _MessageList(docs: docs, myUid: myUid);
                },
              ),
            ),
            TgChatInput(controller: _input, onSend: _send),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }
}

class _Msg {
  final String text;
  final String userId;
  final String userName;
  final DateTime? time;
  _Msg(this.text, this.userId, this.userName, this.time);
}

class _MessageList extends StatelessWidget {
  final List<QueryDocumentSnapshot> docs;
  final String myUid;
  const _MessageList({required this.docs, required this.myUid});

  @override
  Widget build(BuildContext context) {
    final msgs = docs.map((d) {
      final m = d.data()! as Map<String, dynamic>;
      final ts = m['timestamp'];
      return _Msg(
        (m['message'] ?? '') as String,
        (m['userId'] ?? '') as String,
        (m['userName'] ?? 'Student') as String,
        ts is Timestamp ? ts.toDate() : null,
      );
    }).toList();

    // Newest first, because the list is reversed so it stays anchored to the bottom.
    final reversed = msgs.reversed.toList();
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      itemCount: reversed.length,
      itemBuilder: (_, i) {
        final m = reversed[i];
        final newer = i > 0 ? reversed[i - 1] : null;
        final older = i < reversed.length - 1 ? reversed[i + 1] : null;
        final isMe = m.userId == myUid;
        final time = m.time ?? DateTime.now();
        final firstOfRun = older == null || older.userId != m.userId ||
            (older.time != null && !isSameDay(older.time!, time));
        final lastOfRun = newer == null || newer.userId != m.userId;
        final showDate = older == null || (older.time != null && !isSameDay(older.time!, time));

        return Column(
          children: [
            if (showDate) TgDatePill(formatDay(time)),
            TgBubble(
              text: m.text,
              isMe: isMe,
              senderName: !isMe && firstOfRun ? m.userName : null,
              time: time,
              pending: m.time == null,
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
