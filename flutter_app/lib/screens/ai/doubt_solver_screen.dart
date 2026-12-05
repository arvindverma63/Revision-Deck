import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';

const _kSuggestions = {
  'GATE': ['Explain deadlock with an example', 'TCP vs UDP — key differences', 'What is normalization in DBMS?'],
  'JEE': ["Explain Newton's third law simply", 'How do I balance redox reactions?', 'What is a definite integral?'],
  'NEET': ['Explain the structure of a neuron', 'What is the Krebs cycle?', 'Mitosis vs meiosis'],
  'UPSC': ['Explain Fundamental Rights briefly', 'What causes monsoons in India?', 'Role of the Finance Commission'],
};
const _kDefaultSuggestions = [
  'Explain this topic like I am a beginner',
  'Give me 3 tips to revise faster',
  'How should I plan my week of study?',
];

class _ChatMsg {
  final String text;
  final bool fromUser;
  final bool error;
  final DateTime time;
  _ChatMsg(this.text, {required this.fromUser, this.error = false}) : time = DateTime.now();
}

class DoubtSolverScreen extends StatefulWidget {
  final String exam;
  const DoubtSolverScreen({super.key, required this.exam});

  @override
  State<DoubtSolverScreen> createState() => _DoubtSolverScreenState();
}

class _DoubtSolverScreenState extends State<DoubtSolverScreen> with AutomaticKeepAliveClientMixin {
  final _input = TextEditingController();
  final List<_ChatMsg> _messages = [];
  bool _thinking = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _ask([String? preset]) async {
    final question = (preset ?? _input.text).trim();
    if (question.isEmpty || _thinking) return;
    _input.clear();
    setState(() {
      _messages.add(_ChatMsg(question, fromUser: true));
      _thinking = true;
    });
    try {
      final res = await context.read<ApiService>().post('/ai/solve-doubt', {
        'question': question,
        'exam': widget.exam,
      });
      if (!mounted) return;
      setState(() => _messages.add(_ChatMsg(res.data['data']['answer'] as String, fromUser: false)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(_ChatMsg(apiErrorMessage(e), fromUser: false, error: true)));
    } finally {
      if (mounted) setState(() => _thinking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final suggestions = _kSuggestions[widget.exam] ?? _kDefaultSuggestions;
    final items = <Widget>[
      TgBubble(
        text: "Hi! I'm your AI tutor for ${widget.exam}. Ask me any concept or doubt from your syllabus "
            'and I\'ll explain it step by step.',
        isMe: false,
        senderName: 'AI Tutor',
        time: _messages.isEmpty ? DateTime.now() : _messages.first.time,
        showAvatarSpace: true,
        avatar: const TgAvatar(name: 'AI', size: 34, icon: Icons.auto_awesome),
      ),
      for (var i = 0; i < _messages.length; i++) _bubble(i),
      if (_thinking)
        const Padding(
          padding: EdgeInsets.only(left: 40),
          child: TgTypingBubble(label: 'thinking'),
        ),
    ];

    return TgChatBackground(
      child: Column(
        children: [
          Expanded(
            child: SelectionArea(
              child: ListView(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                children: items.reversed.toList(),
              ),
            ),
          ),
          if (_messages.isEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                itemCount: suggestions.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) => ActionChip(
                  label: Text(suggestions[i]),
                  labelStyle: tgStyle(14, color: kText),
                  backgroundColor: Colors.white.withValues(alpha: 0.9),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: () => _ask(suggestions[i]),
                ),
              ),
            ),
          TgChatInput(
            controller: _input,
            onSend: _ask,
            enabled: !_thinking,
            hint: 'Ask a doubt…',
          ),
        ],
      ),
    );
  }

  Widget _bubble(int i) {
    final m = _messages[i];
    final next = i < _messages.length - 1 ? _messages[i + 1] : null;
    final lastOfRun = next == null || next.fromUser != m.fromUser;
    final prev = i > 0 ? _messages[i - 1] : null;
    final firstOfRun = !m.fromUser && (prev == null || prev.fromUser);
    return TgBubble(
      text: m.error ? '⚠ ${m.text}' : m.text,
      isMe: m.fromUser,
      senderName: firstOfRun ? 'AI Tutor' : null,
      time: m.time,
      tail: lastOfRun || _thinking,
      rich: !m.fromUser && !m.error,
      textColor: m.error ? kDanger : null,
      showAvatarSpace: true,
      avatar: const TgAvatar(name: 'AI', size: 34, icon: Icons.auto_awesome),
    );
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }
}
