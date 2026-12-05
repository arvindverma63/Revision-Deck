import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../widgets/flashcard_widget.dart';
import '../../widgets/tg_widgets.dart';
import '../../app_theme.dart';

class PracticeScreen extends StatefulWidget {
  final DeckModel deck;
  final bool canEdit;

  const PracticeScreen({super.key, required this.deck, this.canEdit = false});

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  List<CardModel> _cards = [];
  int _index = 0;
  int _known = 0;
  bool _loading = true;
  bool _done = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCards();
  }

  Future<void> _loadCards() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ApiService>().get('/cards/list', params: {'deck_id': widget.deck.id});
      if (!mounted) return;
      setState(() {
        _cards = (res.data['data'] as List).map((j) => CardModel.fromJson(j)).toList();
        _index = 0;
        _known = 0;
        _done = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _loading = false;
      });
    }
  }

  void _next(bool known) {
    setState(() {
      if (known) _known++;
      if (_index + 1 >= _cards.length) {
        _done = true;
      } else {
        _index++;
      }
    });
  }

  void _restart() => setState(() {
        _index = 0;
        _known = 0;
        _done = false;
      });

  Future<void> _addCard() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddCardSheet(deckId: widget.deck.id),
    );
    if (added == true) _loadCards();
  }

  @override
  Widget build(BuildContext context) {
    final showProgress = !_loading && !_done && _cards.isNotEmpty;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.deck.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tgStyle(18, w: FontWeight.w500, color: Colors.white)),
            Text(
              showProgress ? 'Card ${_index + 1} of ${_cards.length}' : widget.deck.exam,
              style: tgStyle(13, color: Colors.white.withValues(alpha: 0.75)),
            ),
          ],
        ),
        actions: [
          if (widget.canEdit)
            IconButton(icon: const Icon(Icons.add_card_outlined), tooltip: 'Add card', onPressed: _addCard),
        ],
        bottom: showProgress
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(
                  value: (_index + 1) / _cards.length,
                  minHeight: 3,
                  backgroundColor: kHeaderDark,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              )
            : null,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return TgEmptyState(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load cards",
        message: _error,
        actionLabel: 'Try again',
        onAction: _loadCards,
      );
    }
    if (_cards.isEmpty) {
      return TgEmptyState(
        icon: Icons.style_outlined,
        title: 'No cards yet',
        message: widget.canEdit
            ? 'Add your first flashcard to start practising.'
            : 'This deck has no cards to practise yet.',
        actionLabel: widget.canEdit ? 'Add card' : null,
        onAction: widget.canEdit ? _addCard : null,
      );
    }
    if (_done) return _Result(known: _known, total: _cards.length, onRestart: _restart);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          children: [
            Expanded(child: FlashcardWidget(card: _cards[_index])),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _next(false),
                    icon: const Icon(Icons.close, size: 20),
                    label: const Text("Don't know"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kDanger,
                      backgroundColor: kSurface,
                      side: BorderSide(color: kDanger.withValues(alpha: 0.35)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _next(true),
                    icon: const Icon(Icons.check, size: 20),
                    label: const Text('Know it'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  final int known;
  final int total;
  final VoidCallback onRestart;

  const _Result({required this.known, required this.total, required this.onRestart});

  @override
  Widget build(BuildContext context) {
    final ratio = total > 0 ? known / total : 0.0;
    final pct = (ratio * 100).round();
    final color = pct >= 70 ? kSuccess : (pct >= 50 ? kWarning : kDanger);
    final headline = pct >= 70 ? 'Great work!' : (pct >= 50 ? 'Good progress' : 'Keep practising');

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 132,
              height: 132,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: ratio,
                    strokeWidth: 8,
                    backgroundColor: kDivider,
                    valueColor: AlwaysStoppedAnimation(color),
                    strokeCap: StrokeCap.round,
                  ),
                  Center(child: Text('$pct%', style: tgStyle(32, w: FontWeight.w500, color: color))),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(headline, style: tgStyle(20, w: FontWeight.w500)),
            const SizedBox(height: 4),
            Text('You knew $known of $total cards', style: tgStyle(15, color: kSub)),
            const SizedBox(height: 28),
            SizedBox(
              width: 220,
              child: FilledButton.icon(
                onPressed: onRestart,
                icon: const Icon(Icons.replay, size: 20),
                label: const Text('Practise again'),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back to decks')),
          ],
        ),
      ),
    );
  }
}

class _AddCardSheet extends StatefulWidget {
  final int deckId;
  const _AddCardSheet({required this.deckId});

  @override
  State<_AddCardSheet> createState() => _AddCardSheetState();
}

class _AddCardSheetState extends State<_AddCardSheet> {
  final _question = TextEditingController();
  final _answer = TextEditingController();
  bool _saving = false;
  bool _addedAny = false;
  String? _error;

  Future<void> _save({required bool addAnother}) async {
    if (_question.text.trim().isEmpty || _answer.text.trim().isEmpty) {
      setState(() => _error = 'Enter both a question and an answer');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<ApiService>().post('/cards/create', {
        'deck_id': widget.deckId,
        'question': _question.text.trim(),
        'answer': _answer.text.trim(),
      });
      _addedAny = true;
      if (!mounted) return;
      if (addAnother) {
        _question.clear();
        _answer.clear();
        setState(() => _saving = false);
        showTgSnack(context, 'Card added');
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() {
        _saving = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _addedAny);
      },
      child: Padding(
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
                Text('New card', style: tgStyle(19, w: FontWeight.w500)),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      TextField(
                        controller: _question,
                        autofocus: true,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        style: tgStyle(16),
                        decoration: const InputDecoration(labelText: 'Question'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _answer,
                        minLines: 1,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        style: tgStyle(16),
                        decoration: InputDecoration(labelText: 'Answer', errorText: _error, errorMaxLines: 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => _save(addAnother: true),
                      child: const Text('Save & add another'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : () => _save(addAnother: false),
                      child: _saving
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _question.dispose();
    _answer.dispose();
    super.dispose();
  }
}
