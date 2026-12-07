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
    final maxWidth = MediaQuery.of(context).size.width * 0.80;
    final metaColor = isMe ? kBubbleOutMeta : kHint;
    final subtitle = poll.isQuiz
        ? 'Quiz'
        : (poll.allowsMultiple ? 'Multiple-choice poll' : 'Anonymous poll');
    final voterLabel = poll.totalVoters == 0
        ? (poll.isQuiz ? 'Tap an option to answer' : 'No votes yet')
        : '${poll.totalVoters} ${poll.totalVoters == 1 ? (poll.isQuiz ? 'answer' : 'vote') : (poll.isQuiz ? 'answers' : 'votes')}';

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth, minWidth: 220),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: isMe ? kBubbleOut : kSurface,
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
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(senderName!,
                  style: tgStyle(14, w: FontWeight.w500, color: avatarColors(senderName!).last)),
            ),
          Row(
            children: [
              Icon(
                poll.isQuiz ? Icons.lightbulb_outline : Icons.poll_outlined,
                size: 15,
                color: kPrimary,
              ),
              const SizedBox(width: 5),
              Text(subtitle, style: tgStyle(12.5, w: FontWeight.w500, color: kPrimary)),
              if (voting) ...[
                const Spacer(),
                const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8)),
              ],
            ],
          ),
          const SizedBox(height: 5),
          Text(poll.question, style: tgStyle(15.5, w: FontWeight.w600, height: 1.3)),
          const SizedBox(height: 10),
          ...poll.options.map((opt) => _PollOptionRow(
                poll: poll,
                option: opt,
                onTap: voting ? null : () => onVote(opt.index),
              )),
          if (poll.isQuiz && poll.hasVoted && poll.explanation != null) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: kPrimary.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.auto_awesome, size: 15, color: kPrimary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(poll.explanation!, style: tgStyle(13, color: kText, height: 1.35)),
                  ),
                ],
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
    final revealed = poll.hasVoted;
    final isSelected = poll.myVotes.contains(option.index);
    final isCorrect = poll.isQuiz && revealed && poll.correctOption == option.index;
    final isWrongPick = poll.isQuiz && revealed && isSelected && poll.correctOption != option.index;

    final Color barColor;
    if (isCorrect) {
      barColor = kSuccess;
    } else if (isWrongPick) {
      barColor = kDanger;
    } else if (isSelected) {
      barColor = kPrimary;
    } else {
      barColor = kHint;
    }

    final fraction = revealed ? poll.optionFraction(option.votes) : 0.0;
    final pct = poll.optionPercent(option.votes);

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isCorrect
                  ? kSuccess.withValues(alpha: 0.7)
                  : (isWrongPick
                      ? kDanger.withValues(alpha: 0.7)
                      : (isSelected ? kPrimary.withValues(alpha: 0.5) : kDivider)),
            ),
            color: Colors.white.withValues(alpha: 0.65),
          ),
          clipBehavior: Clip.antiAlias,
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
                      child: Container(color: barColor.withValues(alpha: 0.18)),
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
                          style: tgStyle(13, w: FontWeight.w600, color: barColor),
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
                          w: isSelected || isCorrect ? FontWeight.w500 : FontWeight.w400,
                          color: kText,
                        ),
                      ),
                    ),
                    if (isCorrect)
                      const Icon(Icons.check_circle, size: 18, color: kSuccess)
                    else if (isWrongPick)
                      const Icon(Icons.cancel, size: 18, color: kDanger)
                    else if (isSelected)
                      const Icon(Icons.check_circle, size: 18, color: kPrimary),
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
  bool _allowsMultiple = false;
  int _correctOption = 0;
  bool _showAi = false;
  int _aiCount = 1;
  bool _generating = false;
  bool _posting = false;
  String? _error;
  List<GeneratedQuizDraft> _generatedBatch = [];

  @override
  void initState() {
    super.initState();
    _showAi = widget.initialQuiz;
  }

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
      setState(() => _error = 'Enter a topic or paste notes for AI quiz generation.');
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
      // Map selected radio index among non-empty options.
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, scroll) => Column(
            children: [
              const TgSheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                child: Row(
                  children: [
                    Text(_isQuiz ? 'New quiz' : 'New poll', style: tgStyle(19, w: FontWeight.w500)),
                    const Spacer(),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Poll')),
                        ButtonSegment(value: true, label: Text('Quiz')),
                      ],
                      selected: {_isQuiz},
                      onSelectionChanged: (s) => setState(() {
                        _isQuiz = s.first;
                        _generatedBatch = [];
                        _error = null;
                      }),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  children: [
                    if (_isQuiz) _buildAiCard(),
                    if (_error != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(_error!, style: tgStyle(13.5, color: kDanger)),
                      ),
                    ],
                    if (_isQuiz && _generatedBatch.isNotEmpty)
                      _buildGeneratedBatch()
                    else ...[
                      TextField(
                        controller: _question,
                        minLines: 1,
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        style: tgStyle(16),
                        decoration: const InputDecoration(labelText: 'Question'),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _isQuiz ? 'Options (tap circle to mark correct)' : 'Poll options',
                              style: tgStyle(13.5, w: FontWeight.w500, color: kPrimary),
                            ),
                          ),
                          if (_options.length < 6)
                            TextButton.icon(
                              onPressed: _addOption,
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add'),
                            ),
                        ],
                      ),
                      ...List.generate(_options.length, (i) {
                        final isCorrect = _isQuiz && _correctOption == i;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              if (_isQuiz)
                                IconButton(
                                  icon: Icon(
                                    isCorrect ? Icons.check_circle : Icons.radio_button_unchecked,
                                    color: isCorrect ? kSuccess : kSub,
                                  ),
                                  tooltip: 'Mark as correct answer',
                                  onPressed: () => setState(() => _correctOption = i),
                                ),
                              Expanded(
                                child: TextField(
                                  controller: _options[i],
                                  textCapitalization: TextCapitalization.sentences,
                                  style: tgStyle(15),
                                  decoration: InputDecoration(
                                    hintText: 'Option ${i + 1}',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              if (_options.length > 2)
                                IconButton(
                                  icon: const Icon(Icons.close, size: 18, color: kSub),
                                  onPressed: () => _removeOption(i),
                                ),
                            ],
                          ),
                        );
                      }),
                      if (_isQuiz) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _explanation,
                          minLines: 1,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          style: tgStyle(14.5),
                          decoration: const InputDecoration(
                            labelText: 'Explanation (optional, shown after answer)',
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('Allow multiple answers', style: tgStyle(15)),
                          value: _allowsMultiple,
                          activeThumbColor: kPrimary,
                          onChanged: (v) => setState(() => _allowsMultiple = v),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _posting || _generating
                          ? null
                          : (_isQuiz && _generatedBatch.isNotEmpty ? _postBatch : _submitManual),
                      child: _posting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(_isQuiz && _generatedBatch.isNotEmpty
                              ? 'Post ${_generatedBatch.length} quizzes'
                              : (_isQuiz ? 'Post quiz' : 'Post poll')),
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

  Widget _buildAiCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kPrimary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kPrimary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _showAi = !_showAi),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: kPrimary, size: 18),
                const SizedBox(width: 8),
                Text('AI Quiz Generator', style: tgStyle(14.5, w: FontWeight.w600, color: kPrimary)),
                const Spacer(),
                Icon(_showAi ? Icons.expand_less : Icons.expand_more, color: kPrimary),
              ],
            ),
          ),
          if (_showAi) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _aiTopic,
              textCapitalization: TextCapitalization.sentences,
              style: tgStyle(15),
              decoration: InputDecoration(
                labelText: 'Topic (e.g. Deadlock, Polity, Thermodynamics)',
                isDense: true,
                suffixText: widget.groupExam.isNotEmpty ? widget.groupExam : null,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _aiNotes,
              minLines: 1,
              maxLines: 3,
              style: tgStyle(14),
              decoration: const InputDecoration(
                labelText: 'Or paste study notes (optional)',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 6,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Count:', style: tgStyle(13, color: kSub)),
                      const SizedBox(width: 6),
                      ...[1, 3, 5].map((n) => Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: ChoiceChip(
                              label: Text('$n'),
                              selected: _aiCount == n,
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) => setState(() => _aiCount = n),
                            ),
                          )),
                    ],
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _generating ? null : _generateAi,
                    icon: _generating
                        ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome, size: 16),
                    label: Text(_generating ? 'Generating...' : 'Generate'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGeneratedBatch() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Generated ${_generatedBatch.length} quizzes',
                style: tgStyle(14, w: FontWeight.w600, color: kPrimary)),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() {
                _applyDraft(_generatedBatch.first);
                _generatedBatch = [];
              }),
              child: const Text('Edit 1 manually'),
            ),
          ],
        ),
        ..._generatedBatch.asMap().entries.map((e) {
          final idx = e.key + 1;
          final d = e.value;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: kBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Q$idx. ${d.question}', style: tgStyle(14.5, w: FontWeight.w500)),
                const SizedBox(height: 6),
                ...d.options.asMap().entries.map((o) {
                  final ok = o.key == d.correctOption;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(
                      children: [
                        Icon(ok ? Icons.check_circle : Icons.circle_outlined,
                            size: 14, color: ok ? kSuccess : kSub),
                        const SizedBox(width: 6),
                        Expanded(child: Text(o.value, style: tgStyle(13.5, color: ok ? kText : kSub))),
                      ],
                    ),
                  );
                }),
              ],
            ),
          );
        }),
      ],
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
