import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/ai_quota.dart';
import '../../models/aspirant_profile.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/profile_button.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';
import '../profile/aspirant_profile_screen.dart';
import 'doubt_solver_screen.dart';
import 'deck_builder_screen.dart';
import '../notifications/notifications_screen.dart';

class AiGeneratorScreen extends StatefulWidget {
  const AiGeneratorScreen({super.key});

  @override
  State<AiGeneratorScreen> createState() => _AiGeneratorScreenState();
}

class _AiGeneratorScreenState extends State<AiGeneratorScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _askKey = GlobalKey<DoubtSolverScreenState>();
  final _cardsKey = GlobalKey<FlashcardGeneratorState>();
  String _exam = 'GATE';
  String _name = '';
  int? _targetYear;
  AspirantProfile? _profile;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() => setState(() {}));
    _loadProfile();
  }

  Future<void> _loadProfile({bool refresh = false}) async {
    final api = context.read<ApiService>();
    try {
      final me = await api.me(refresh: refresh);
      final exam = ((me['exam'] as String?) ?? '').trim();
      if (mounted) {
        setState(() {
          if (exam.isNotEmpty) _exam = exam;
          _name = (me['name'] as String?) ?? '';
          _targetYear = me['target_year'] as int?;
        });
      }
    } catch (_) {}
    try {
      final p = await api.aspirant(refresh: refresh);
      if (mounted) setState(() => _profile = p);
    } catch (_) {}
  }

  Future<void> _editProfile() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AspirantProfileScreen()),
    );
    if (saved == true) _loadProfile(refresh: true);
  }

  void _makeFlashcards(String text) {
    _tabs.animateTo(1);
    _cardsKey.currentState?.generateFrom(normalizeAiText(text).replaceAll('**', ''));
  }

  @override
  Widget build(BuildContext context) {
    final onAsk = _tabs.index == 0;
    return Scaffold(
      appBar: AppBar(
        leading: const TgProfileButton(),
        leadingWidth: kProfileLeadingWidth,
        titleSpacing: 4,
        title: const Text('AI Tutor'),
        actions: [
          if (onAsk) ...[
            IconButton(
              icon: const Icon(Icons.history),
              tooltip: 'Chat history',
              onPressed: () => _askKey.currentState?.showAllChats(),
            ),
            IconButton(
              icon: const Icon(Icons.add_comment_outlined),
              tooltip: 'New chat',
              onPressed: () => _askKey.currentState?.clear(),
            ),
          ],
          const NotificationBell(),
          TgAppBarChip(
            label: _exam,
            onTap: () async {
              final v = await pickExam(context, _exam);
              if (v != null) setState(() => _exam = v);
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [Tab(text: 'Ask'), Tab(text: 'Flashcards')],
        ),
      ),
      // IndexedStack keeps both tabs alive so "Make flashcards" can hand text to the generator immediately.
      body: Column(
        children: [
          ValueListenableBuilder<AiQuota?>(
            valueListenable: ApiService.aiQuota,
            builder: (ctx, q, _) {
              if (q == null) return const SizedBox.shrink();
              final c = ctx.tg;
              final kind = onAsk ? 'chat' : 'deck';
              final exhausted = q.isExhaustedFor(kind);
              return InkWell(
                onTap: () => showAiQuotaSheet(ctx),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(bottom: BorderSide(color: c.divider, width: 0.7)),
                  ),
                  child: Row(
                    children: [
                      AiQuotaPill(kind: kind),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          q.isPro
                              ? 'Monthly Standard · Tap for daily usage'
                              : (exhausted
                                  ? 'Limit reached · Upgrade for more'
                                  : 'Free tier · Tap for limits & Standard'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tgStyle(12.5, color: c.sub),
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 17, color: c.hint),
                    ],
                  ),
                ),
              );
            },
          ),
          Expanded(
            child: IndexedStack(
              index: _tabs.index,
              children: [
                DoubtSolverScreen(
                  key: _askKey,
                  exam: _exam,
                  name: _name,
                  profile: _profile,
                  targetYear: _targetYear,
                  onEditProfile: _editProfile,
                  onMakeFlashcards: _makeFlashcards,
                ),
                FlashcardGenerator(key: _cardsKey, exam: _exam, profile: _profile),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }
}

class FlashcardGenerator extends StatefulWidget {
  final String exam;
  final AspirantProfile? profile;
  const FlashcardGenerator({super.key, required this.exam, required this.profile});

  @override
  State<FlashcardGenerator> createState() => FlashcardGeneratorState();
}

class FlashcardGeneratorState extends State<FlashcardGenerator> with AutomaticKeepAliveClientMixin {
  final _notes = TextEditingController();
  final _topic = TextEditingController();
  bool _fromTopic = false;
  int _count = 10;
  List<CardModel> _cards = [];
  bool _loading = false;
  bool _saving = false;
  int _saved = 0;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  void generateFrom(String text) {
    setState(() {
      _fromTopic = false;
      _notes.text = text;
    });
    _generate();
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    final notes = _notes.text.trim();
    final topic = _topic.text.trim();
    if (_fromTopic && topic.isEmpty) {
      setState(() => _error = 'Enter a topic, e.g. "Paging in operating systems".');
      return;
    }
    if (!_fromTopic && notes.length < 40) {
      setState(() => _error = 'Paste a bit more text (at least a few sentences) so the AI has enough to work with.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _cards = [];
    });
    try {
      final res = await context.read<ApiService>().post('/ai/generate-flashcards', {
        if (_fromTopic) 'topic': topic else 'text': notes,
        'exam': widget.exam,
        'count': _count,
      });
      if (!mounted) return;
      setState(() {
        _cards = (res.data['data'] as List).asMap().entries.map((e) => CardModel(
              id: e.key,
              deckId: 0,
              question: '${e.value['question']}',
              answer: '${e.value['answer']}',
            )).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveToDeck() async {
    final suggested = _fromTopic && _topic.text.trim().isNotEmpty
        ? _topic.text.trim()
        : '${widget.exam} — AI flashcards';
    final name = await promptTgText(context, title: 'Save as deck', initial: suggested, hint: 'Deck name');
    if (name == null || name.isEmpty || !mounted) return;
    setState(() {
      _saving = true;
      _saved = 0;
    });
    final api = context.read<ApiService>();
    try {
      final res = await api.post('/decks/create', {
        'title': name,
        'exam': widget.exam,
        'subject': _fromTopic ? _topic.text.trim() : 'AI generated',
      });
      final deckId = res.data['data']['deck_id'];
      for (final card in _cards) {
        await api.post('/cards/create', {'deck_id': deckId, 'question': card.question, 'answer': card.answer});
        if (mounted) setState(() => _saved++);
      }
      if (mounted) showTgSnack(context, 'Saved "$name" with ${_cards.length} cards to My decks');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<String> get _topicIdeas {
    final weak = widget.profile?.weakSubjects ?? const <String>[];
    final all = kExamSubjects[widget.exam] ?? const <String>[];
    return [...weak, ...all.where((s) => !weak.contains(s))].take(8).toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.tg;
    return ColoredBox(
      color: c.bg,
      child: ListView(
        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          FadeSlideIn(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Material(
                color: kPrimary.withValues(alpha: c.isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => DeckBuilderScreen(initialTopic: _topic.text.trim()))),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const TgAvatar(name: 'sched', size: 40, icon: Icons.event_repeat,
                            colors: [Color(0xFF82B1FF), Color(0xFF665FFF)]),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('AI deck builder', style: tgStyle(15, w: FontWeight.w500)),
                              Text('Choose level and quantity, get decks daily or weekly with reminders',
                                  style: tgStyle(13, color: c.sub)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right, color: kPrimary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            color: c.surface,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, icon: Icon(Icons.notes, size: 18), label: Text('From notes')),
                ButtonSegment(value: true, icon: Icon(Icons.topic_outlined, size: 18), label: Text('From topic')),
              ],
              selected: {_fromTopic},
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: kPrimary.withValues(alpha: 0.12),
                selectedForegroundColor: kPrimary,
                textStyle: tgStyle(14, w: FontWeight.w500),
              ),
              onSelectionChanged: (s) => setState(() {
                _fromTopic = s.first;
                _error = null;
              }),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SizeTransition(sizeFactor: anim, child: child),
            ),
            child: _fromTopic ? _topicInput() : _notesInput(),
          ),
          Container(
            color: c.surface,
            padding: const EdgeInsets.fromLTRB(20, 4, 16, 12),
            child: Row(
              children: [
                Text('Cards', style: tgStyle(15, color: c.sub)),
                const SizedBox(width: 12),
                for (final n in const [10, 15, 20])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('$n'),
                      selected: _count == n,
                      showCheckmark: false,
                      labelStyle: tgStyle(14, w: FontWeight.w500, color: _count == n ? Colors.white : c.text),
                      selectedColor: kPrimary,
                      backgroundColor: c.bg,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      onSelected: (_) => setState(() => _count = n),
                    ),
                  ),
              ],
            ),
          ),
          TgFootnote(widget.profile?.isPersonalised == true
              ? 'Cards are pitched at your level for ${widget.exam}, using your aspirant profile.'
              : 'Tip: set up your aspirant profile in Settings so cards match your level.'),
          if (_error != null)
            FadeSlideIn(
              child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: TgInlineError(_error!)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.icon(
              onPressed: _loading ? null : _generate,
              icon: _loading
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome, size: 20),
              label: Text(_loading ? 'Generating $_count cards…' : 'Generate flashcards'),
            ),
          ),
          if (_cards.isNotEmpty) ...[
            const SizedBox(height: 16),
            TgSection(
              header: '${_cards.length} flashcards',
              children: [
                for (var i = 0; i < _cards.length; i++)
                  FadeSlideIn(
                    key: ValueKey('card-${_cards[i].question}'),
                    delay: Duration(milliseconds: 40 * (i < 12 ? i : 12)),
                    child: _GeneratedCard(index: i + 1, card: _cards[i], showDivider: i != _cards.length - 1),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(
                onPressed: _saving ? null : _saveToDeck,
                icon: const Icon(Icons.library_add_outlined, size: 20),
                label: Text(_saving ? 'Saving $_saved of ${_cards.length}…' : 'Save as deck'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _notesInput() => Container(
        key: const ValueKey('notes'),
        color: context.tg.surface,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: TextField(
          controller: _notes,
          minLines: 5,
          maxLines: 12,
          textCapitalization: TextCapitalization.sentences,
          style: tgStyle(15, height: 1.4),
          decoration: const InputDecoration(
            hintText: 'Paste a chapter summary, class notes or any topic text…',
          ),
        ),
      );

  Widget _topicInput() => Container(
        key: const ValueKey('topic'),
        color: context.tg.surface,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _topic,
              textCapitalization: TextCapitalization.sentences,
              style: tgStyle(16),
              decoration: const InputDecoration(labelText: 'Topic', hintText: 'e.g. Paging in operating systems'),
              onSubmitted: (_) => _generate(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final idea in _topicIdeas)
                  ActionChip(
                    label: Text(idea),
                    labelStyle: tgStyle(13),
                    backgroundColor: context.tg.bg,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onPressed: () => setState(() => _topic.text = idea),
                  ),
              ],
            ),
          ],
        ),
      );

  @override
  void dispose() {
    _notes.dispose();
    _topic.dispose();
    super.dispose();
  }
}

class _GeneratedCard extends StatefulWidget {
  final int index;
  final CardModel card;
  final bool showDivider;
  const _GeneratedCard({required this.index, required this.card, required this.showDivider});

  @override
  State<_GeneratedCard> createState() => _GeneratedCardState();
}

class _GeneratedCardState extends State<_GeneratedCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return InkWell(
      onTap: () => setState(() => _open = !_open),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
        decoration: BoxDecoration(
          border: widget.showDivider ? Border(bottom: BorderSide(color: c.divider, width: 0.7)) : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 28,
              child: Text('${widget.index}.', style: tgStyle(15, w: FontWeight.w500, color: kPrimary)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.card.question, style: tgStyle(15, w: FontWeight.w500, height: 1.35)),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 180),
                    crossFadeState: _open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                    firstChild: const SizedBox(width: double.infinity),
                    secondChild: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(widget.card.answer, style: tgStyle(15, color: c.sub, height: 1.4)),
                    ),
                  ),
                ],
              ),
            ),
            AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(Icons.expand_more, color: c.hint),
            ),
          ],
        ),
      ),
    );
  }
}
