import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  static const _minNotes = 40;

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      showTgSnack(context, 'Clipboard is empty. Copy some notes first.');
      return;
    }
    setState(() {
      _notes.text = text;
      _error = null;
    });
  }

  void _openDeckBuilder() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => DeckBuilderScreen(initialTopic: _topic.text.trim())));

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.tg;
    return ColoredBox(
      color: c.bg,
      child: ListView(
        padding: EdgeInsets.fromLTRB(14, 14, 14, 28 + MediaQuery.paddingOf(context).bottom),
        children: [
          FadeSlideIn(child: _composer()),
          if (_cards.isNotEmpty) ...[
            const SizedBox(height: 20),
            _resultsHeader(),
            const SizedBox(height: 10),
            for (var i = 0; i < _cards.length; i++)
              FadeSlideIn(
                key: ValueKey('card-${_cards[i].question}'),
                delay: Duration(milliseconds: 40 * (i < 12 ? i : 12)),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _GeneratedCard(index: i + 1, card: _cards[i]),
                ),
              ),
          ] else if (!_loading) ...[
            const SizedBox(height: 20),
            _howItWorks(),
          ],
          const SizedBox(height: 20),
          _sectionLabel('Automate'),
          const SizedBox(height: 8),
          _deckBuilderTile(),
        ],
      ),
    );
  }

  BoxDecoration _panel() {
    final c = context.tg;
    return BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: c.divider.withValues(alpha: 0.8)),
      boxShadow: c.isDark
          ? null
          : [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 3))],
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Text(text.toUpperCase(),
            style: tgStyle(12, w: FontWeight.w600, color: context.tg.sub).copyWith(letterSpacing: 0.8)),
      );

  Widget _composer() {
    final c = context.tg;
    final personalised = widget.profile?.isPersonalised == true;
    return Container(
      decoration: _panel(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: kPrimary.withValues(alpha: c.isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.style_outlined, color: kPrimary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Create flashcards', style: tgStyle(17, w: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text('AI turns your notes or a topic into ${widget.exam} Q&A cards',
                        style: tgStyle(13, color: c.sub)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _sourceToggle(),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SizeTransition(sizeFactor: anim, child: child),
            ),
            child: _fromTopic ? _topicInput() : _notesInput(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text('Number of cards', style: tgStyle(14, w: FontWeight.w500))),
              _countPicker(),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            FadeSlideIn(child: TgInlineError(_error!)),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: _loading ? null : _generate,
              style: FilledButton.styleFrom(
                backgroundColor: kPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                textStyle: tgStyle(15, w: FontWeight.w600),
              ),
              icon: _loading
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome, size: 20),
              label: Text(_loading ? 'Generating $_count cards…' : 'Generate $_count flashcards'),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(personalised ? Icons.verified_outlined : Icons.info_outline,
                  size: 16, color: personalised ? kPrimary : c.hint),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  personalised
                      ? 'Pitched at your level using your aspirant profile.'
                      : 'Set up your aspirant profile (tap your photo → Settings) so cards match your level.',
                  style: tgStyle(12.5, color: c.sub, height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Two-option pill toggle (notes / topic).
  Widget _sourceToggle() {
    final c = context.tg;
    Widget option(bool topic, IconData icon, String label) {
      final on = _fromTopic == topic;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
            _fromTopic = topic;
            _error = null;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 38,
            decoration: BoxDecoration(
              color: on ? c.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              boxShadow: on && !c.isDark
                  ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1))]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: on ? kPrimary : c.sub),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tgStyle(14, w: FontWeight.w600, color: on ? c.text : c.sub)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          option(false, Icons.notes_rounded, 'From notes'),
          option(true, Icons.lightbulb_outline, 'From a topic'),
        ],
      ),
    );
  }

  Widget _countPicker() {
    final c = context.tg;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final n in const [10, 15, 20])
            GestureDetector(
              onTap: () => setState(() => _count = n),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 46,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _count == n ? kPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('$n',
                    style: tgStyle(14, w: FontWeight.w600, color: _count == n ? Colors.white : c.sub)),
              ),
            ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    final c = context.tg;
    OutlineInputBorder border(Color color, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: color, width: w));
    return InputDecoration(
      hintText: hint,
      hintStyle: tgStyle(14.5, color: c.hint, height: 1.4),
      filled: true,
      fillColor: c.bg,
      isDense: true,
      contentPadding: const EdgeInsets.all(14),
      border: border(c.divider),
      enabledBorder: border(c.divider),
      focusedBorder: border(kPrimary, 1.5),
    );
  }

  Widget _notesInput() {
    final c = context.tg;
    return Column(
      key: const ValueKey('notes'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _notes,
          minLines: 6,
          maxLines: 12,
          textCapitalization: TextCapitalization.sentences,
          style: tgStyle(15, height: 1.45),
          decoration: _fieldDecoration('Paste a chapter summary, class notes or any study text…'),
        ),
        const SizedBox(height: 6),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _notes,
          builder: (ctx, v, child) {
            final n = v.text.trim().length;
            final enough = n >= _minNotes;
            return Row(
              children: [
                Expanded(
                  child: Text(
                    n == 0 ? 'At least a few sentences work best' : (enough ? '$n characters' : '$n / $_minNotes characters minimum'),
                    style: tgStyle(12, color: enough || n == 0 ? c.hint : kDanger),
                  ),
                ),
                if (n > 0)
                  _miniAction(Icons.close, 'Clear', () => setState(() => _notes.clear()))
                else
                  _miniAction(Icons.content_paste, 'Paste', _paste),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _miniAction(IconData icon, String label, VoidCallback onTap) => TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: TextButton.styleFrom(
          foregroundColor: kPrimary,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          textStyle: tgStyle(13, w: FontWeight.w600),
        ),
      );

  Widget _topicInput() {
    final c = context.tg;
    final ideas = _topicIdeas;
    return Column(
      key: const ValueKey('topic'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _topic,
          textCapitalization: TextCapitalization.sentences,
          style: tgStyle(15.5),
          textInputAction: TextInputAction.go,
          onChanged: (_) => setState(() {}), // keeps the matching suggestion chip highlighted
          decoration: _fieldDecoration('e.g. Paging in operating systems').copyWith(
            prefixIcon: Icon(Icons.search, color: c.hint, size: 20),
          ),
          onSubmitted: (_) => _generate(),
        ),
        if (ideas.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Suggested for ${widget.exam}', style: tgStyle(12.5, w: FontWeight.w500, color: c.sub)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final idea in ideas)
                ChoiceChip(
                  label: Text(idea),
                  selected: _topic.text.trim() == idea,
                  showCheckmark: false,
                  labelStyle: tgStyle(13,
                      w: FontWeight.w500, color: _topic.text.trim() == idea ? kPrimary : c.text),
                  selectedColor: kPrimary.withValues(alpha: 0.12),
                  backgroundColor: c.surface,
                  side: BorderSide(color: _topic.text.trim() == idea ? kPrimary : c.divider),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  onSelected: (_) => setState(() {
                    _topic.text = idea;
                    _error = null;
                  }),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _howItWorks() {
    final c = context.tg;
    Widget step(IconData icon, String title, String sub) => Expanded(
          child: Column(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: c.bg, shape: BoxShape.circle),
                child: Icon(icon, size: 19, color: kPrimary),
              ),
              const SizedBox(height: 8),
              Text(title, textAlign: TextAlign.center, style: tgStyle(13, w: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(sub, textAlign: TextAlign.center, style: tgStyle(11.5, color: c.sub, height: 1.3)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel('How it works'),
        const SizedBox(height: 8),
        Container(
          decoration: _panel(),
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              step(Icons.edit_note, 'Add notes', 'Paste text or pick a topic'),
              step(Icons.auto_awesome, 'Generate', 'AI writes exam-style Q&A'),
              step(Icons.library_add_check_outlined, 'Save & practise', 'Keep them as a deck'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _resultsHeader() {
    final c = context.tg;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${_cards.length} flashcards ready', style: tgStyle(16, w: FontWeight.w600)),
              Text('Tap a card to see its answer', style: tgStyle(12.5, color: c.sub)),
            ],
          ),
        ),
        FilledButton.tonalIcon(
          onPressed: _saving ? null : _saveToDeck,
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.library_add_outlined, size: 18),
          label: Text(_saving ? '$_saved/${_cards.length}' : 'Save as deck'),
          style: FilledButton.styleFrom(
            foregroundColor: kPrimary,
            backgroundColor: kPrimary.withValues(alpha: 0.12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            textStyle: tgStyle(13.5, w: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _deckBuilderTile() {
    final c = context.tg;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: _panel(),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _openDeckBuilder,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF82B1FF), Color(0xFF665FFF)]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.event_repeat, color: Colors.white, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Scheduled decks', style: tgStyle(15, w: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('Get new AI decks daily or weekly, with reminders',
                          style: tgStyle(12.5, color: c.sub, height: 1.3)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: c.hint),
              ],
            ),
          ),
        ),
      ),
    );
  }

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
  const _GeneratedCard({required this.index, required this.card});

  @override
  State<_GeneratedCard> createState() => _GeneratedCardState();
}

class _GeneratedCardState extends State<_GeneratedCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _open ? kPrimary.withValues(alpha: 0.5) : c.divider.withValues(alpha: 0.8)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: kPrimary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('${widget.index}', style: tgStyle(12.5, w: FontWeight.w700, color: kPrimary)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.card.question, style: tgStyle(15, w: FontWeight.w500, height: 1.38)),
                      AnimatedCrossFade(
                        duration: const Duration(milliseconds: 180),
                        crossFadeState: _open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                        firstChild: const SizedBox(width: double.infinity),
                        secondChild: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(10)),
                          child: Text(widget.card.answer, style: tgStyle(14.5, color: c.text, height: 1.45)),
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
        ),
      ),
    );
  }
}
