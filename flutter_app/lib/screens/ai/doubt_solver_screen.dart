import 'dart:convert';
import 'package:dio/dio.dart' show FormData, MultipartFile;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/aspirant_profile.dart';
import '../../models/history_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/voice_doubt_sheet.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'chat_history_screen.dart';
import 'scan_question_screen.dart';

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
  static int _seq = 0;
  final int id = _seq++;
  final String text;
  final bool fromUser;
  final bool error;
  final String? retryPrompt;
  final String? retryDisplay;
  final String? retryPhoto;
  final DateTime time;
  _ChatMsg(this.text,
      {required this.fromUser, this.error = false, this.retryPrompt, this.retryDisplay, this.retryPhoto, DateTime? time})
      : time = time ?? DateTime.now();
}

class DoubtSolverScreen extends StatefulWidget {
  final String exam;
  final String name;
  final AspirantProfile? profile;
  final int? targetYear;
  final VoidCallback onEditProfile;
  final ValueChanged<String> onMakeFlashcards;

  const DoubtSolverScreen({
    super.key,
    required this.exam,
    required this.name,
    required this.profile,
    required this.targetYear,
    required this.onEditProfile,
    required this.onMakeFlashcards,
  });

  @override
  State<DoubtSolverScreen> createState() => DoubtSolverScreenState();
}

class DoubtSolverScreenState extends State<DoubtSolverScreen> with AutomaticKeepAliveClientMixin {
  final _input = TextEditingController();
  final List<_ChatMsg> _messages = [];
  bool _thinking = false;
  bool _openingChat = false;
  int? _chatId;
  String? _topic;
  List<AiChat> _recent = [];

  @override
  bool get wantKeepAlive => true;

  bool get hasMessages => _messages.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    try {
      final res = await context.read<ApiService>().get('/chats/list');
      if (!mounted) return;
      setState(() => _recent = (res.data['data'] as List)
          .map((j) => AiChat.fromJson(Map<String, dynamic>.from(j as Map)))
          .take(3)
          .toList());
    } catch (_) {}
  }

  void clear() {
    setState(() {
      _messages.clear();
      _thinking = false;
      _chatId = null;
      _topic = null;
    });
    _loadRecent();
  }

  /// Loads a saved chat so the student can read and continue it.
  Future<void> openChat(int chatId) async {
    setState(() {
      _openingChat = true;
      _messages.clear();
    });
    try {
      final res = await context.read<ApiService>().get('/chats/messages', params: {'chat_id': chatId});
      final data = res.data['data'] as Map;
      if (!mounted) return;
      setState(() {
        _chatId = chatId;
        _topic = (data['chat'] as Map)['topic'] as String?;
        for (final m in data['messages'] as List) {
          final fromUser = m['role'] == 'user';
          final display = m['display'] as String?;
          _messages.add(_ChatMsg(
            fromUser ? ((display ?? '').isNotEmpty ? display! : m['content'] as String) : m['content'] as String,
            fromUser: fromUser,
            time: DateTime.tryParse((m['created_at'] ?? '') as String)?.toLocal(),
          ));
        }
      });
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<void> _renameTopic() async {
    final id = _chatId;
    if (id == null) return;
    final t = await promptTgText(context, title: 'Rename chat', initial: _topic ?? '', hint: 'Topic');
    if (t == null || t.isEmpty || !mounted) return;
    try {
      await context.read<ApiService>().post('/chats/rename', {'chat_id': id, 'topic': t});
      if (mounted) setState(() => _topic = t);
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  AspirantProfile? get _p => widget.profile;

  List<String> get _subjects {
    final weak = _p?.weakSubjects ?? const <String>[];
    final all = kExamSubjects[widget.exam] ?? const <String>[];
    return [...weak, ...all.where((s) => !weak.contains(s))];
  }

  String get _focus {
    final weak = _p?.weakSubjects ?? const <String>[];
    return weak.isEmpty ? 'the topics most likely to be asked' : weak.take(3).join(', ');
  }

  Future<void> ask([String? preset, String? display]) async {
    final question = (preset ?? _input.text).trim();
    if (question.isEmpty || _thinking) return;
    if (preset == null) _input.clear();
    FocusScope.of(context).unfocus();

    final history = _messages
        .where((m) => !m.error)
        .map((m) => {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text})
        .toList();
    final historyTail = history.length > 6 ? history.sublist(history.length - 6) : history;

    setState(() {
      _messages.add(_ChatMsg(display ?? question, fromUser: true));
      _thinking = true;
    });
    try {
      final res = await context.read<ApiService>().post('/ai/solve-doubt', {
        'question': question,
        'exam': widget.exam,
        if (display != null) 'display': display,
        if (_chatId != null) 'chat_id': _chatId else 'history': historyTail,
      });
      if (!mounted) return;
      final data = res.data['data'] as Map;
      setState(() {
        _messages.add(_ChatMsg(data['answer'] as String, fromUser: false));
        if (data['chat_id'] != null) _chatId = (data['chat_id'] as num).toInt();
        if (data['topic'] is String) _topic = data['topic'] as String;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(_ChatMsg(apiErrorMessage(e),
          fromUser: false, error: true, retryPrompt: question, retryDisplay: display)));
    } finally {
      if (mounted) setState(() => _thinking = false);
    }
  }

  // ─── Quick actions ─────────────────────────────────────────────────────────
  void _todayPlan() {
    final hours = _p?.dailyHours ?? 4;
    final h = hours == hours.roundToDouble() ? hours.toInt().toString() : hours.toStringAsFixed(1);
    ask(
      'Make me a focused study plan for today with about $h hours of study, split into timed blocks with short breaks. '
          'Prioritise $_focus. End with one quick revision task and one tip to stay consistent.',
      "Plan my study day ($h h)",
    );
  }

  Future<void> _quiz() async {
    final subject = await _pickSubject('Quiz me on…');
    if (subject == null) return;
    ask(
      'Give me a 5-question multiple-choice quiz on $subject for ${widget.exam}, at my level. '
          'Number the questions and give options A to D on separate lines. '
          'After all questions, write "Answers:" and list each answer with a one-line explanation.',
      'Quiz me on $subject',
    );
  }

  Future<void> _explain() async {
    final subject = await _pickSubject('Which subject?');
    if (subject == null || !mounted) return;
    final topic = await promptTgText(context, title: 'Topic in $subject', hint: 'e.g. Paging, Rotational motion');
    if (topic == null || topic.isEmpty) return;
    ask(
      'Explain "$topic" ($subject) step by step from the basics, then give one solved example of the kind asked in '
          '${widget.exam}, and finish with 2 common mistakes students make.',
      'Explain $topic',
    );
  }

  void _strategy() {
    final year = widget.targetYear != null ? ' ${widget.targetYear}' : '';
    ask(
      'Give me a 2-week revision strategy for ${widget.exam}$year based on my profile. '
          'Prioritise $_focus, mention when to take mock tests, and how to review mistakes.',
      'My 2-week revision strategy',
    );
  }

  /// Photo → on-device OCR → editable text → the same text doubt flow (no image leaves the phone).
  Future<void> scanQuestion() async {
    if (_thinking) return;
    ImageSource? source;
    await showTgActions(context, title: 'Scan a question', actions: [
      TgAction(Icons.photo_camera_outlined, 'Take a photo', () => source = ImageSource.camera,
          subtitle: 'Point at one question in your book or paper'),
      TgAction(Icons.photo_library_outlined, 'Choose from gallery', () => source = ImageSource.gallery,
          subtitle: 'A screenshot or saved photo'),
    ]);
    if (source == null || !mounted) return;
    final result = await Navigator.of(context, rootNavigator: true).push<ScanResult>(
      MaterialPageRoute(builder: (_) => ScanQuestionScreen(source: source!)),
    );
    if (result == null || !mounted) return;
    if (result.photoPath != null) {
      askPhoto(result.photoPath!);
      return;
    }
    final text = result.text ?? '';
    if (text.trim().isEmpty) return;
    final shown = text.length > 280 ? '${text.substring(0, 277)}…' : text;
    ask(
      'This question was scanned from a photo with OCR, so some symbols may be garbled '
          '(powers, fractions, subscripts, Greek letters, options running together). Interpret them sensibly '
          'and briefly say what you assumed if something was unclear. Solve it step by step for ${widget.exam}, '
          'and if options are given, state the correct option. End with the final answer on its own line.\n\n'
          'Question:\n$text',
      '📷 $shown',
    );
  }

  /// Pro: speak the doubt (Hindi/English); the transcript goes through the normal text flow.
  Future<void> askByVoice() async {
    if (_thinking) return;
    final text = await showVoiceDoubtSheet(context);
    if (text == null || text.trim().isEmpty || !mounted) return;
    final shown = text.length > 280 ? '${text.substring(0, 277)}…' : text;
    ask(text, '🎤 $shown');
  }

  /// Sends the photo itself to the vision tutor (handwriting, diagrams, maths). Uses the photo-doubt allowance.
  Future<void> askPhoto(String path) async {
    if (_thinking) return;
    const shown = '📷 Photo question';
    final history = _messages
        .where((m) => !m.error)
        .map((m) => {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text})
        .toList();
    final historyTail = history.length > 6 ? history.sublist(history.length - 6) : history;

    setState(() {
      _messages.add(_ChatMsg(shown, fromUser: true));
      _thinking = true;
    });
    try {
      final res = await context.read<ApiService>().postMultipart(
          '/ai/solve-photo',
          FormData.fromMap({
            'image': await MultipartFile.fromFile(path, filename: path.split(RegExp(r'[\\/]')).last),
            'exam': widget.exam,
            if (_chatId != null) 'chat_id': _chatId.toString() else 'history': jsonEncode(historyTail),
          }));
      if (!mounted) return;
      final data = res.data['data'] as Map;
      setState(() {
        _messages.add(_ChatMsg(data['answer'] as String, fromUser: false));
        if (data['chat_id'] != null) _chatId = (data['chat_id'] as num).toInt();
        if (data['topic'] is String) _topic = data['topic'] as String;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() =>
          _messages.add(_ChatMsg(apiErrorMessage(e), fromUser: false, error: true, retryPhoto: path)));
    } finally {
      if (mounted) setState(() => _thinking = false);
    }
  }

  Future<String?> _pickSubject(String title) async {
    final options = _subjects;
    if (options.isEmpty) {
      return promptTgText(context, title: title, hint: 'Subject', capitalization: TextCapitalization.words);
    }
    return showTgPicker<String>(context, title: title, options: options, selected: '');
  }

  // ─── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TgChatBackground(
      child: Column(
        children: [
          Expanded(
            child: _openingChat
                ? const Center(child: CircularProgressIndicator(color: Colors.white))
                : (_messages.isEmpty && !_thinking ? _buildHome() : _buildChat()),
          ),
          TgChatInput(
            controller: _input,
            onSend: ask,
            enabled: !_thinking,
            hint: 'Ask a doubt…',
            leading: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                icon: Icon(Icons.document_scanner_outlined, color: context.tg.sub),
                tooltip: 'Scan a question',
                onPressed: _thinking ? null : scanQuestion,
              ),
              IconButton(
                icon: Icon(Icons.mic_none_rounded, color: context.tg.sub),
                tooltip: 'Ask by voice (Pro)',
                onPressed: _thinking ? null : askByVoice,
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _buildHome() {
    final firstName = widget.name.trim().split(' ').first;
    final weak = _p?.weakSubjects ?? const <String>[];
    final suggestions = weak.isNotEmpty
        ? [
            'Explain the basics of ${weak.first}',
            if (weak.length > 1) 'Most important topics in ${weak[1]}',
            'Common mistakes in ${weak.first}',
          ]
        : (_kSuggestions[widget.exam] ?? _kDefaultSuggestions);

    final actions = [
      (Icons.event_note, 'Plan my day', 'Timed blocks', const [Color(0xFF72D5FD), Color(0xFF2A9EF1)], _todayPlan),
      (Icons.quiz_outlined, 'Quiz me', '5 quick MCQs', const [Color(0xFFFFCD6A), Color(0xFFFFA85C)], _quiz),
      (Icons.lightbulb_outline, 'Explain', 'Any topic', const [Color(0xFFA0DE7E), Color(0xFF54CB68)], _explain),
      (Icons.route_outlined, 'Revision plan', 'Next 2 weeks', const [Color(0xFF82B1FF), Color(0xFF665FFF)], _strategy),
      (Icons.document_scanner_outlined, 'Scan a question', 'Photo to answer',
          const [Color(0xFFFF9AA2), Color(0xFFE5484D)], scanQuestion),
      (Icons.history, 'Past chats', 'Pick up again', const [Color(0xFFB0BEC5), Color(0xFF607D8B)], showAllChats),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      children: [
        FadeSlideIn(
          child: TgBubble(
            text: "Hi${firstName.isNotEmpty ? ' $firstName' : ''}! I'm your AI tutor for ${widget.exam}. "
                'Pick a quick action below or ask me anything from your syllabus.',
            isMe: false,
            senderName: 'AI Tutor',
            time: DateTime.now(),
            showAvatarSpace: true,
            avatar: const TgAvatar(name: 'AI', size: 34, icon: Icons.auto_awesome),
          ),
        ),
        const SizedBox(height: 4),
        FadeSlideIn(delay: const Duration(milliseconds: 80), child: _profileCard()),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.75,
          children: [
            for (var i = 0; i < actions.length; i++)
              FadeSlideIn(
                delay: Duration(milliseconds: 140 + i * 60),
                child: _ActionCard(
                  icon: actions[i].$1,
                  title: actions[i].$2,
                  subtitle: actions[i].$3,
                  colors: actions[i].$4,
                  onTap: actions[i].$5,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          delay: const Duration(milliseconds: 420),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in suggestions)
                ActionChip(
                  label: Text(s),
                  labelStyle: tgStyle(14),
                  backgroundColor: context.tg.surface.withValues(alpha: 0.92),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: () => ask(s),
                ),
            ],
          ),
        ),
        if (_recent.isNotEmpty) ...[
          const SizedBox(height: 16),
          FadeSlideIn(
            delay: const Duration(milliseconds: 480),
            child: Material(
              color: context.tg.surface,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 6, 2),
                    child: Row(
                      children: [
                        Text('Recent chats', style: tgStyle(15, w: FontWeight.w500, color: kPrimary)),
                        const Spacer(),
                        TextButton(onPressed: showAllChats, child: const Text('See all')),
                      ],
                    ),
                  ),
                  for (var i = 0; i < _recent.length; i++)
                    InkWell(
                      onTap: () => openChat(_recent[i].id),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                        child: Row(
                          children: [
                            TgAvatar(name: _recent[i].topic, size: 38),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_recent[i].topic,
                                      maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: tgStyle(15, w: FontWeight.w500)),
                                  Text(
                                    normalizeAiText(_recent[i].preview).replaceAll('**', '').replaceAll('\n', ' '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tgStyle(13, color: context.tg.sub),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(timeAgo(_recent[i].updatedAt), style: tgStyle(12, color: context.tg.hint)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Opens the saved-chats list; continues the chosen chat or starts a new one.
  Future<void> showAllChats() async {
    final chosen = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => const ChatHistoryScreen()),
    );
    if (!mounted) return;
    if (chosen == null) {
      _loadRecent();
    } else if (chosen == 0) {
      clear();
    } else {
      openChat(chosen);
    }
  }

  Widget _profileCard() {
    final c = context.tg;
    final p = _p;
    final personalised = p != null && p.isPersonalised;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.onEditProfile,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: personalised
              ? Row(
                  children: [
                    const Icon(Icons.verified, color: kSuccess, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tuned for you', style: tgStyle(15, w: FontWeight.w500)),
                          const SizedBox(height: 2),
                          Text(
                            [
                              '${widget.exam}${widget.targetYear != null ? ' ${widget.targetYear}' : ''}',
                              if (p.weakSubjects.isNotEmpty) 'Focus: ${p.weakSubjects.take(2).join(', ')}',
                              kAiLanguages[p.language] ?? 'English',
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tgStyle(13, color: c.sub),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.edit_outlined, color: c.hint, size: 20),
                  ],
                )
              : Row(
                  children: [
                    const Pulse(
                      child: TgAvatar(name: 'P', size: 40, icon: Icons.person_search,
                          colors: [Color(0xFFE0A2F3), Color(0xFFD669ED)]),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Personalise your tutor', style: tgStyle(15, w: FontWeight.w500)),
                          const SizedBox(height: 2),
                          Text('Add your weak subjects and goal for tailored plans and quizzes.',
                              style: tgStyle(13, color: c.sub)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: kPrimary),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildChat() {
    final lastAi = _messages.lastIndexWhere((m) => !m.fromUser);
    final items = <Widget>[];
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      final next = i < _messages.length - 1 ? _messages[i + 1] : null;
      final prev = i > 0 ? _messages[i - 1] : null;
      final lastOfRun = next == null || next.fromUser != m.fromUser;
      items.add(FadeSlideIn(
        key: ValueKey('msg-${m.id}'),
        offset: Offset(m.fromUser ? 0.08 : -0.08, 0.02),
        child: Column(
          crossAxisAlignment: m.fromUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            TgBubble(
              text: m.error ? '⚠ ${m.text}' : m.text,
              isMe: m.fromUser,
              senderName: !m.fromUser && (prev == null || prev.fromUser) ? 'AI Tutor' : null,
              time: m.time,
              tail: lastOfRun || (i == _messages.length - 1 && _thinking),
              rich: !m.fromUser && !m.error,
              textColor: m.error ? kDanger : null,
              showAvatarSpace: true,
              avatar: const TgAvatar(name: 'AI', size: 34, icon: Icons.auto_awesome),
            ),
            if (!m.fromUser) _messageActions(m, isLatest: i == lastAi && !_thinking),
          ],
        ),
      ));
    }
    if (_thinking) {
      items.add(const Padding(
        key: ValueKey('typing'),
        padding: EdgeInsets.only(left: 40),
        child: TgTypingBubble(label: 'thinking'),
      ));
    }

    return Column(
      children: [
        if (_topic != null)
          FadeSlideIn(
            offset: const Offset(0, -0.3),
            child: Material(
              color: context.tg.surface.withValues(alpha: 0.92),
              child: InkWell(
                onTap: _renameTopic,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.topic_outlined, size: 18, color: kPrimary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_topic!,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: tgStyle(14.5, w: FontWeight.w500)),
                      ),
                      Text('Saved', style: tgStyle(12, color: kSuccess)),
                      const SizedBox(width: 6),
                      Icon(Icons.edit_outlined, size: 16, color: context.tg.hint),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: SelectionArea(
            child: ListView(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              children: items.reversed.toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _messageActions(_ChatMsg m, {required bool isLatest}) {
    if (m.error) {
      return Padding(
        padding: const EdgeInsets.only(left: 40, bottom: 6),
        child: _SmallChip(
            icon: Icons.refresh,
            label: 'Retry',
            onTap: () => m.retryPhoto != null ? askPhoto(m.retryPhoto!) : ask(m.retryPrompt, m.retryDisplay)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 40, bottom: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _SmallChip(
            icon: Icons.copy,
            label: 'Copy',
            onTap: () {
              Clipboard.setData(ClipboardData(text: normalizeAiText(m.text).replaceAll('**', '')));
              showTgSnack(context, 'Copied to clipboard');
            },
          ),
          _SmallChip(icon: Icons.style_outlined, label: 'Make flashcards', onTap: () => widget.onMakeFlashcards(m.text)),
          if (isLatest) ...[
            _SmallChip(
              icon: Icons.child_care,
              label: 'Explain simpler',
              onTap: () => ask('Explain your last answer more simply, as if I am a beginner, with an everyday analogy.',
                  'Explain simpler'),
            ),
            _SmallChip(
              icon: Icons.science_outlined,
              label: 'Give an example',
              onTap: () => ask('Give me one more solved example on this, at exam level.', 'Give an example'),
            ),
            _SmallChip(
              icon: Icons.quiz_outlined,
              label: 'Quiz me on this',
              onTap: () => ask(
                  'Quiz me with 3 multiple-choice questions on what you just explained. '
                  'Put the answers with explanations at the end under "Answers:".',
                  'Quiz me on this'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(14),
      elevation: 0.5,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              TgAvatar(name: title, size: 40, icon: icon, colors: colors),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: tgStyle(14.5, w: FontWeight.w500)),
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(12.5, color: c.sub)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SmallChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.tg.surface.withValues(alpha: 0.9),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: kPrimary),
              const SizedBox(width: 4),
              Text(label, style: tgStyle(13, w: FontWeight.w500, color: kPrimary)),
            ],
          ),
        ),
      ),
    );
  }
}
