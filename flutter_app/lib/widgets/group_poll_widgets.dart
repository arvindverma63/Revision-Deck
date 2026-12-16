import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/group_message_model.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import 'chat_widgets.dart';
import 'tg_widgets.dart';

class GroupPollBubble extends StatelessWidget {
  final GroupPoll poll;
  final bool isMe;
  final String? senderName;
  final DateTime time;
  final bool tail;
  final Widget? avatar;
  final bool showAvatarSpace;
  final bool voting;
  final ValueChanged<int> onVote;

  const GroupPollBubble({
    super.key,
    required this.poll,
    required this.isMe,
    this.senderName,
    required this.time,
    this.tail = true,
    this.avatar,
    this.showAvatarSpace = false,
    this.voting = false,
    required this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final maxWidth = MediaQuery.of(context).size.width * 0.80;
    final metaColor = isMe ? c.bubbleOutMeta : c.hint;
    final badgeColor = poll.isQuiz ? const Color(0xFF7B6CF6) : kPrimary;
    final badgeLabel = poll.isQuiz
        ? 'Quiz'
        : (poll.allowsMultiple ? 'Multiple choice' : 'Poll');
    final voterLabel = poll.totalVoters == 0
        ? (poll.isQuiz ? 'Tap an option to answer' : 'Tap to vote')
        : '${poll.totalVoters} ${poll.totalVoters == 1 ? (poll.isQuiz ? 'answer' : 'vote') : (poll.isQuiz ? 'answers' : 'votes')}';

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth, minWidth: 230),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
      decoration: BoxDecoration(
        color: isMe ? c.bubbleOut : c.surface,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(!isMe && tail ? 5 : 16),
          bottomRight: Radius.circular(isMe && tail ? 5 : 16),
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 1, offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (senderName != null && !isMe)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(senderName!,
                  style: tgStyle(14, w: FontWeight.w500, color: avatarColors(senderName!).last)),
            ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      poll.isQuiz ? Icons.lightbulb_rounded : Icons.poll_rounded,
                      size: 13,
                      color: badgeColor,
                    ),
                    const SizedBox(width: 4),
                    Text(badgeLabel, style: tgStyle(11.5, w: FontWeight.w600, color: badgeColor)),
                  ],
                ),
              ),
              if (voting) ...[
                const Spacer(),
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 1.8, color: badgeColor),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(poll.question, style: tgStyle(15.5, w: FontWeight.w600, height: 1.32)),
          const SizedBox(height: 10),
          ...poll.options.map((opt) => _PollOptionRow(
                poll: poll,
                option: opt,
                onTap: voting ? null : () => onVote(opt.index),
              )),
          if (poll.isQuiz && poll.hasVoted && poll.explanation != null) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: c.isDark ? 0.45 : 0.72),
                borderRadius: BorderRadius.circular(10),
                border: Border(left: BorderSide(color: badgeColor, width: 3)),
              ),
              child: Text(
                poll.explanation!,
                style: tgStyle(13, color: c.text, height: 1.35),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(voterLabel, style: tgStyle(12, color: metaColor)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatTime(time), style: tgStyle(12, color: metaColor)),
                  if (isMe) ...[
                    const SizedBox(width: 3),
                    Icon(Icons.done, size: 15, color: metaColor),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(top: 2, bottom: tail ? 6 : 1),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe && showAvatarSpace) ...[
            SizedBox(width: 34, child: tail ? avatar : null),
            const SizedBox(width: 6),
          ],
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

class _PollOptionRow extends StatelessWidget {
  final GroupPoll poll;
  final GroupPollOption option;
  final VoidCallback? onTap;

  const _PollOptionRow({
    required this.poll,
    required this.option,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final revealed = poll.hasVoted;
    final isSelected = poll.myVotes.contains(option.index);
    final isCorrect = poll.isQuiz && revealed && poll.correctOption == option.index;
    final isWrongPick = poll.isQuiz && revealed && isSelected && poll.correctOption != option.index;

    final Color accent;
    if (isCorrect) {
      accent = kSuccess;
    } else if (isWrongPick) {
      accent = kDanger;
    } else if (isSelected) {
      accent = kPrimary;
    } else {
      accent = c.sub;
    }

    final fraction = revealed ? poll.optionFraction(option.votes) : 0.0;
    final pct = poll.optionPercent(option.votes);

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: c.surface.withValues(alpha: c.isDark ? 0.55 : 0.78),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                width: (isCorrect || isWrongPick || isSelected) ? 1.2 : 0.8,
                color: isCorrect
                    ? kSuccess.withValues(alpha: 0.7)
                    : (isWrongPick
                        ? kDanger.withValues(alpha: 0.7)
                        : (isSelected ? kPrimary.withValues(alpha: 0.6) : c.divider)),
              ),
            ),
            child: Stack(
              children: [
                if (revealed)
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: fraction),
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                      builder: (_, val, __) => FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: val,
                        child: Container(color: accent.withValues(alpha: 0.16)),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Row(
                    children: [
                      if (revealed) ...[
                        SizedBox(
                          width: 38,
                          child: Text(
                            '$pct%',
                            style: tgStyle(13, w: FontWeight.w700, color: accent),
                          ),
                        ),
                      ] else ...[
                        Icon(
                          poll.allowsMultiple ? Icons.check_box_outline_blank : Icons.radio_button_unchecked,
                          size: 18,
                          color: kPrimary,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          option.text,
                          style: tgStyle(
                            14.5,
                            w: (isSelected || isCorrect) ? FontWeight.w500 : FontWeight.w400,
                            color: c.text,
                          ),
                        ),
                      ),
                      if (isCorrect)
                        const Icon(Icons.check_circle_rounded, size: 18, color: kSuccess)
                      else if (isWrongPick)
                        const Icon(Icons.cancel_rounded, size: 18, color: kDanger)
                      else if (isSelected)
                        const Icon(Icons.check_circle_rounded, size: 18, color: kPrimary),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Telegram-style 2x2 tile attachment sheet for group chat.
class GroupShareSheet extends StatelessWidget {
  final VoidCallback onPoll;
  final VoidCallback onQuiz;
  final VoidCallback onGallery;
  final VoidCallback onCamera;
  final VoidCallback onVideo;
  final VoidCallback onFile;

  const GroupShareSheet({
    super.key,
    required this.onPoll,
    required this.onQuiz,
    required this.onGallery,
    required this.onCamera,
    required this.onVideo,
    required this.onFile,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TgSheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
                child: Text('Share in group', style: tgStyle(17, w: FontWeight.w600)),
              ),
              Row(
                children: [
                  Expanded(
                    child: _ShareTile(
                      icon: Icons.poll_rounded,
                      label: 'Voting Poll',
                      subtitle: 'Ask the group',
                      colors: const [Color(0xFF4CA5FF), Color(0xFF2B7CE9)],
                      onTap: () {
                        Navigator.pop(context);
                        onPoll();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ShareTile(
                      icon: Icons.lightbulb_rounded,
                      label: 'Quiz & AI',
                      subtitle: 'MCQ or AI generate',
                      colors: const [Color(0xFF8E7CFF), Color(0xFF634FE0)],
                      onTap: () {
                        Navigator.pop(context);
                        onQuiz();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _ShareTile(
                      icon: Icons.photo_library_rounded,
                      label: 'Photo',
                      subtitle: 'Edit & share',
                      colors: const [Color(0xFF6AD074), Color(0xFF42A84C)],
                      onTap: () {
                        Navigator.pop(context);
                        onGallery();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ShareTile(
                      icon: Icons.photo_camera_rounded,
                      label: 'Camera',
                      subtitle: 'Take a photo',
                      colors: const [Color(0xFF4DDAC8), Color(0xFF20B2A1)],
                      onTap: () {
                        Navigator.pop(context);
                        onCamera();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _ShareTile(
                      icon: Icons.videocam_rounded,
                      label: 'Video',
                      subtitle: 'Trim & compress',
                      colors: const [Color(0xFFFF8A65), Color(0xFFF4511E)],
                      onTap: () {
                        Navigator.pop(context);
                        onVideo();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ShareTile(
                      icon: Icons.insert_drive_file_rounded,
                      label: 'File',
                      subtitle: 'PDF, notes, docs',
                      colors: const [Color(0xFF9CA3AF), Color(0xFF6B7280)],
                      onTap: () {
                        Navigator.pop(context);
                        onFile();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;

  const _ShareTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Material(
      color: c.bg,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                ),
                child: Icon(icon, color: Colors.white, size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(14.5, w: FontWeight.w600)),
                    const SizedBox(height: 1),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tgStyle(12, color: c.sub)),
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

class CreatePollSheet extends StatefulWidget {
  final int groupId;
  final String groupExam;
  final String userName;
  final bool initialQuiz;

  const CreatePollSheet({
    super.key,
    required this.groupId,
    required this.groupExam,
    required this.userName,
    this.initialQuiz = false,
  });

  @override
  State<CreatePollSheet> createState() => _CreatePollSheetState();
}

class _CreatePollSheetState extends State<CreatePollSheet> {
  final _chat = ChatService();
  final _question = TextEditingController();
  final _explanation = TextEditingController();
  final _aiTopic = TextEditingController();
  final _aiNotes = TextEditingController();
  final List<TextEditingController> _options = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];

  late bool _isQuiz = widget.initialQuiz;
  late bool _aiMode = widget.initialQuiz;
  bool _allowsMultiple = false;
  int _correctOption = 0;
  int _aiCount = 1;
  bool _generating = false;
  bool _posting = false;
  String? _error;
  List<GeneratedQuizDraft> _generatedBatch = [];

  void _addOption() {
    if (_options.length >= 6) return;
    setState(() => _options.add(TextEditingController()));
  }

  void _removeOption(int index) {
    if (_options.length <= 2) return;
    setState(() {
      _options[index].dispose();
      _options.removeAt(index);
      if (_correctOption >= _options.length) {
        _correctOption = _options.length - 1;
      }
    });
  }

  void _applyDraft(GeneratedQuizDraft draft) {
    _question.text = draft.question;
    _explanation.text = draft.explanation;
    while (_options.length < draft.options.length) {
      _options.add(TextEditingController());
    }
    while (_options.length > draft.options.length && _options.length > 2) {
      _options.removeLast().dispose();
    }
    for (var i = 0; i < draft.options.length; i++) {
      _options[i].text = draft.options[i];
    }
    _correctOption = draft.correctOption.clamp(0, _options.length - 1);
  }

  Future<void> _generateAi() async {
    final topic = _aiTopic.text.trim();
    final notes = _aiNotes.text.trim();
    if (topic.isEmpty && notes.isEmpty) {
      setState(() => _error = 'Enter a topic or paste study material.');
      return;
    }
    setState(() {
      _generating = true;
      _error = null;
      _generatedBatch = [];
    });
    try {
      final drafts = await _chat.generateQuizzes(
        context.read<ApiService>(),
        groupId: widget.groupId,
        topic: topic,
        exam: widget.groupExam,
        notes: notes,
        count: _aiCount,
      );
      if (!mounted) return;
      setState(() {
        _generating = false;
        _isQuiz = true;
        if (drafts.length == 1) {
          _applyDraft(drafts.first);
          _generatedBatch = [];
          _aiMode = false; // Show the pre-filled manual editor for quick review & post.
        } else {
          _generatedBatch = drafts;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _generating = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  Future<void> _postBatch() async {
    if (_generatedBatch.isEmpty) return;
    final api = context.read<ApiService>();
    setState(() {
      _posting = true;
      _error = null;
    });
    final created = <GroupMessage>[];
    try {
      for (final d in _generatedBatch) {
        final msg = await _chat.createPoll(
          api,
          groupId: widget.groupId,
          userName: widget.userName,
          question: d.question,
          pollType: 'quiz',
          options: d.options,
          correctOption: d.correctOption,
          explanation: d.explanation,
        );
        created.add(msg);
      }
      if (mounted) Navigator.pop(context, created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _posting = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  Future<void> _submitManual() async {
    final q = _question.text.trim();
    final opts = _options.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
    if (q.isEmpty) {
      setState(() => _error = 'Enter a question');
      return;
    }
    if (opts.length < 2) {
      setState(() => _error = 'Enter at least 2 options');
      return;
    }

    int? correct;
    if (_isQuiz) {
      var seen = -1;
      for (var i = 0; i < _options.length; i++) {
        if (_options[i].text.trim().isEmpty) continue;
        seen++;
        if (i == _correctOption) {
          correct = seen;
          break;
        }
      }
      if (correct == null) {
        setState(() => _error = 'Select a non-empty option as the correct answer');
        return;
      }
    }

    setState(() {
      _posting = true;
      _error = null;
    });
    try {
      final msg = await _chat.createPoll(
        context.read<ApiService>(),
        groupId: widget.groupId,
        userName: widget.userName,
        question: q,
        pollType: _isQuiz ? 'quiz' : 'poll',
        options: opts,
        allowsMultiple: !_isQuiz && _allowsMultiple,
        correctOption: correct,
        explanation: _isQuiz ? _explanation.text.trim() : null,
      );
      if (mounted) Navigator.pop(context, [msg]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _posting = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final maxH = MediaQuery.sizeOf(context).height * 0.90;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_isQuiz) ...[
                        _PillSwitch(
                          leftLabel: 'AI Generator',
                          rightLabel: 'Manual',
                          leftIcon: Icons.auto_awesome,
                          rightIcon: Icons.edit_outlined,
                          leftSelected: _aiMode,
                          onChanged: (left) => setState(() {
                            _aiMode = left;
                            _error = null;
                          }),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (_error != null) _ErrorBanner(_error!),
                      if (_isQuiz && _aiMode)
                        (_generatedBatch.isNotEmpty ? _buildGeneratedBatch() : _buildAiForm())
                      else
                        _buildManualForm(),
                    ],
                  ),
                ),
              ),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final c = context.tg;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(bottom: BorderSide(color: c.divider, width: 0.7)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TgSheetHandle(),
          Row(
            children: [
              IconButton(
                icon: Icon(Icons.close, color: c.sub),
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Text(
                  _isQuiz ? 'New Quiz' : 'New Poll',
                  style: tgStyle(18, w: FontWeight.w600),
                ),
              ),
              _PillSwitch(
                compact: true,
                leftLabel: 'Poll',
                rightLabel: 'Quiz',
                leftSelected: !_isQuiz,
                onChanged: (isPoll) => setState(() {
                  _isQuiz = !isPoll;
                  _generatedBatch = [];
                  _error = null;
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAiForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              AiQuotaPill(kind: 'quiz'),
            ],
          ),
        ),
        _SectionCard(
          label: 'TOPIC OR NOTES',
          children: [
            TextField(
              controller: _aiTopic,
              textCapitalization: TextCapitalization.sentences,
              style: tgStyle(15.5),
              decoration: InputDecoration(
                hintText: 'e.g. Deadlock, Polity, Thermodynamics',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                suffixText: widget.groupExam.isNotEmpty ? widget.groupExam : null,
                suffixStyle: tgStyle(12.5, w: FontWeight.w600, color: kPrimary),
              ),
            ),
            const Divider(height: 1, indent: 14),
            TextField(
              controller: _aiNotes,
              minLines: 2,
              maxLines: 4,
              style: tgStyle(14.5),
              decoration: const InputDecoration(
                hintText: 'Or paste study material here (optional)',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _SectionCard(
          label: 'NUMBER OF QUESTIONS',
          children: [
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [1, 3, 5].map((n) {
                  final sel = _aiCount == n;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: n == 5 ? 0 : 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _aiCount = n),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: sel ? kPrimary.withValues(alpha: 0.14) : context.tg.bg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: sel ? kPrimary : Colors.transparent, width: 1.2),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            n == 1 ? '1 Quiz' : '$n Quizzes',
                            style: tgStyle(14, w: FontWeight.w600, color: sel ? kPrimary : context.tg.text),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            _aiCount == 1
                ? '1 quiz will open in the editor so you can review before posting.'
                : '$_aiCount quizzes will be generated as a pack ready to post.',
            style: tgStyle(12.5, color: context.tg.sub),
          ),
        ),
      ],
    );
  }

  Widget _buildGeneratedBatch() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('${_generatedBatch.length} QUIZZES READY',
                style: tgStyle(12.5, w: FontWeight.w600, color: context.tg.sub, letterSpacing: 0.4)),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() => _generatedBatch = []),
              child: const Text('Regenerate'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _applyDraft(_generatedBatch.first);
                _generatedBatch = [];
                _aiMode = false;
              }),
              child: const Text('Edit 1st'),
            ),
          ],
        ),
        ..._generatedBatch.asMap().entries.map((e) {
          final idx = e.key + 1;
          final d = e.value;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.tg.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Q$idx. ${d.question}', style: tgStyle(15, w: FontWeight.w600)),
                const SizedBox(height: 8),
                ...d.options.asMap().entries.map((o) {
                  final ok = o.key == d.correctOption;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Icon(ok ? Icons.check_circle_rounded : Icons.circle_outlined,
                            size: 16, color: ok ? kSuccess : context.tg.hint),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(o.value,
                              style: tgStyle(14,
                                  w: ok ? FontWeight.w500 : FontWeight.w400,
                                  color: ok ? context.tg.text : context.tg.sub)),
                        ),
                      ],
                    ),
                  );
                }),
                if (d.explanation.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(d.explanation, style: tgStyle(12.5, color: context.tg.sub, height: 1.3)),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildManualForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionCard(
          label: 'QUESTION',
          children: [
            TextField(
              controller: _question,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              style: tgStyle(15.5),
              decoration: const InputDecoration(
                hintText: 'Ask a question...',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _SectionCard(
          label: _isQuiz ? 'ANSWER OPTIONS (TAP TO MARK CORRECT)' : 'POLL OPTIONS',
          trailing: '${_options.length}/6',
          children: [
            ...List.generate(_options.length, (i) {
              final isCorrect = _isQuiz && _correctOption == i;
              return Column(
                children: [
                  if (i > 0) const Divider(height: 1, indent: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      children: [
                        if (_isQuiz)
                          IconButton(
                            icon: Icon(
                              isCorrect ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                              color: isCorrect ? kSuccess : context.tg.hint,
                              size: 22,
                            ),
                            tooltip: 'Mark as correct answer',
                            onPressed: () => setState(() => _correctOption = i),
                          )
                        else
                          const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _options[i],
                            textCapitalization: TextCapitalization.sentences,
                            style: tgStyle(15),
                            decoration: InputDecoration(
                              hintText: 'Option ${i + 1}',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                        if (_options.length > 2)
                          IconButton(
                            icon: Icon(Icons.close, size: 18, color: context.tg.hint),
                            onPressed: () => _removeOption(i),
                          )
                        else
                          const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ],
              );
            }),
            if (_options.length < 6) ...[
              const Divider(height: 1, indent: 14),
              InkWell(
                onTap: _addOption,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(
                    children: [
                      const Icon(Icons.add_circle_outline, size: 20, color: kPrimary),
                      const SizedBox(width: 10),
                      Text('Add an option', style: tgStyle(15, w: FontWeight.w500, color: kPrimary)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        if (_isQuiz)
          _SectionCard(
            label: 'EXPLANATION (SHOWN AFTER ANSWER)',
            children: [
              TextField(
                controller: _explanation,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                style: tgStyle(14.5),
                decoration: const InputDecoration(
                  hintText: 'Optional: explain why the answer is right',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ],
          )
        else
          _SectionCard(
            label: 'SETTINGS',
            children: [
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                title: Text('Multiple answers', style: tgStyle(15)),
                subtitle: Text('Members can select more than one option', style: tgStyle(12.5, color: context.tg.sub)),
                value: _allowsMultiple,
                activeThumbColor: kPrimary,
                onChanged: (v) => setState(() => _allowsMultiple = v),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildFooter() {
    final isAiGenerateStep = _isQuiz && _aiMode && _generatedBatch.isEmpty;
    final busy = _posting || _generating;
    final label = isAiGenerateStep
        ? (_generating ? 'Generating...' : 'Generate with AI')
        : (_isQuiz && _generatedBatch.isNotEmpty
            ? 'Post ${_generatedBatch.length} Quizzes'
            : (_isQuiz ? 'Post Quiz' : 'Post Poll'));

    return Container(
      color: context.tg.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: kPrimary,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: tgStyle(15.5, w: FontWeight.w600),
          ),
          onPressed: busy
              ? null
              : (isAiGenerateStep
                  ? _generateAi
                  : (_isQuiz && _generatedBatch.isNotEmpty ? _postBatch : _submitManual)),
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                )
              : Icon(isAiGenerateStep ? Icons.auto_awesome : Icons.send_rounded, size: 18),
          label: Text(label),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _question.dispose();
    _explanation.dispose();
    _aiTopic.dispose();
    _aiNotes.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }
}

class _SectionCard extends StatelessWidget {
  final String label;
  final String? trailing;
  final List<Widget> children;

  const _SectionCard({required this.label, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
          child: Row(
            children: [
              Text(label, style: tgStyle(12, w: FontWeight.w600, color: c.sub, letterSpacing: 0.4)),
              const Spacer(),
              if (trailing != null) Text(trailing!, style: tgStyle(12, w: FontWeight.w500, color: c.sub)),
            ],
          ),
        ),
        Material(
          color: c.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

class _PillSwitch extends StatelessWidget {
  final String leftLabel;
  final String rightLabel;
  final IconData? leftIcon;
  final IconData? rightIcon;
  final bool leftSelected;
  final ValueChanged<bool> onChanged;
  final bool compact;

  const _PillSwitch({
    required this.leftLabel,
    required this.rightLabel,
    this.leftIcon,
    this.rightIcon,
    required this.leftSelected,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.isDark ? const Color(0xFF0F161E) : (compact ? c.bg : const Color(0xFFE3E5E8)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        children: [
          _tab(c, leftLabel, leftIcon, leftSelected, () => onChanged(true)),
          _tab(c, rightLabel, rightIcon, !leftSelected, () => onChanged(false)),
        ],
      ),
    );
  }

  Widget _tab(TgColors c, String label, IconData? icon, bool selected, VoidCallback onTap) {
    final child = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.symmetric(horizontal: compact ? 13 : 10, vertical: compact ? 6 : 8),
      decoration: BoxDecoration(
        color: selected ? c.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        boxShadow: selected && !c.isDark
            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 3, offset: const Offset(0, 1))]
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: selected ? kPrimary : c.sub),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: tgStyle(13.5, w: selected ? FontWeight.w600 : FontWeight.w500, color: selected ? c.text : c.sub),
          ),
        ],
      ),
    );
    return compact
        ? GestureDetector(onTap: onTap, child: child)
        : Expanded(child: GestureDetector(onTap: onTap, child: child));
  }
}

class _ErrorBanner extends StatelessWidget {
  final String text;
  const _ErrorBanner(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: kDanger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 17, color: kDanger),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: tgStyle(13.5, color: kDanger))),
        ],
      ),
    );
  }
}
