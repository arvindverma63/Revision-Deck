import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import 'doubt_solver_screen.dart';

class AiGeneratorScreen extends StatefulWidget {
  const AiGeneratorScreen({super.key});

  @override
  State<AiGeneratorScreen> createState() => _AiGeneratorScreenState();
}

class _AiGeneratorScreenState extends State<AiGeneratorScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  String _exam = 'GATE';

  @override
  void initState() {
    super.initState();
    _loadExam();
  }

  Future<void> _loadExam() async {
    try {
      final me = await context.read<ApiService>().me();
      final exam = (me['exam'] as String?) ?? '';
      if (kExams.contains(exam) && mounted) setState(() => _exam = exam);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Tutor'),
        actions: [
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
      body: TabBarView(
        controller: _tabs,
        children: [
          DoubtSolverScreen(exam: _exam),
          _FlashcardGenerator(exam: _exam),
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

class _FlashcardGenerator extends StatefulWidget {
  final String exam;
  const _FlashcardGenerator({required this.exam});

  @override
  State<_FlashcardGenerator> createState() => _FlashcardGeneratorState();
}

class _FlashcardGeneratorState extends State<_FlashcardGenerator> with AutomaticKeepAliveClientMixin {
  final _notes = TextEditingController();
  List<CardModel> _cards = [];
  bool _loading = false;
  bool _saving = false;
  int _saved = 0;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    if (_notes.text.trim().length < 40) {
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
        'text': _notes.text.trim(),
        'exam': widget.exam,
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
    final name = await promptTgText(
      context,
      title: 'Save as deck',
      initial: '${widget.exam} — AI flashcards',
      hint: 'Deck name',
    );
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
        'subject': 'AI generated',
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(
      color: kBg,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          TgSection(
            header: 'Your notes',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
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
              ),
            ],
          ),
          TgFootnote('The AI turns your notes into up to 15 question-and-answer cards for ${widget.exam}.'),
          if (_error != null)
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: TgInlineError(_error!)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.icon(
              onPressed: _loading ? null : _generate,
              icon: _loading
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome, size: 20),
              label: Text(_loading ? 'Generating…' : 'Generate flashcards'),
            ),
          ),
          if (_cards.isNotEmpty) ...[
            const SizedBox(height: 16),
            TgSection(
              header: '${_cards.length} flashcards',
              children: [
                for (var i = 0; i < _cards.length; i++)
                  _GeneratedCard(index: i + 1, card: _cards[i], showDivider: i != _cards.length - 1),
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

  @override
  void dispose() {
    _notes.dispose();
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
    return InkWell(
      onTap: () => setState(() => _open = !_open),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
        decoration: BoxDecoration(
          border: widget.showDivider
              ? const Border(bottom: BorderSide(color: kDivider, width: 0.7))
              : null,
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
                      child: Text(widget.card.answer, style: tgStyle(15, color: kSub, height: 1.4)),
                    ),
                  ),
                ],
              ),
            ),
            Icon(_open ? Icons.expand_less : Icons.expand_more, color: kHint),
          ],
        ),
      ),
    );
  }
}
