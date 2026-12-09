import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/deck_model.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';
import 'box_sheets.dart';
import 'practice_screen.dart';

/// Rename a deck, change its details, and edit, add or delete cards.
class DeckEditScreen extends StatefulWidget {
  final DeckModel deck;
  const DeckEditScreen({super.key, required this.deck});

  @override
  State<DeckEditScreen> createState() => _DeckEditScreenState();
}

class _DeckEditScreenState extends State<DeckEditScreen> {
  late final _title = TextEditingController(text: widget.deck.title);
  late final _subject = TextEditingController(text: widget.deck.subject);
  late String _exam = widget.deck.exam.trim().isNotEmpty ? widget.deck.exam.trim() : 'Other';
  late bool _isPublic = widget.deck.isPublic;
  late int? _boxId = widget.deck.boxId;
  late String? _boxName = widget.deck.boxName;
  List<DeckBoxModel> _boxes = [];
  List<CardModel> _cards = [];
  bool _loading = true;
  bool _saving = false;
  bool _changed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCards();
    _loadBoxes();
  }

  Future<void> _loadBoxes() async {
    try {
      final res = await context.read<ApiService>().get('/boxes/list', params: {'filter': 'mine'});
      if (!mounted) return;
      final list = (res.data['data'] as List).map((j) => DeckBoxModel.fromJson(j)).toList();
      setState(() {
        _boxes = list;
        if (_boxId != null && (_boxName == null || _boxName!.isEmpty)) {
          for (final b in list) {
            if (b.id == _boxId) {
              _boxName = b.name;
              break;
            }
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _loadCards() async {
    try {
      final res = await context.read<ApiService>().get('/cards/list', params: {'deck_id': widget.deck.id});
      if (!mounted) return;
      setState(() {
        _cards = (res.data['data'] as List).map((j) => CardModel.fromJson(j)).toList();
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = apiErrorMessage(e);
          _loading = false;
        });
      }
    }
  }

  bool get _detailsDirty =>
      _title.text.trim() != widget.deck.title ||
      _subject.text.trim() != widget.deck.subject ||
      _exam != (widget.deck.exam.trim().isNotEmpty ? widget.deck.exam.trim() : 'Other') ||
      _isPublic != widget.deck.isPublic ||
      _boxId != widget.deck.boxId;

  Future<void> _pickBox() async {
    final api = context.read<ApiService>();
    if (_boxes.isEmpty) await _loadBoxes();
    if (!mounted) return;
    final moved = await showMoveDeckToBoxSheet(
      context,
      DeckModel(
        id: widget.deck.id,
        userId: widget.deck.userId,
        title: _title.text.trim().isNotEmpty ? _title.text.trim() : widget.deck.title,
        exam: _exam,
        subject: _subject.text.trim(),
        isPublic: _isPublic,
        cardCount: _cards.length,
        boxId: _boxId,
        boxName: _boxName,
      ),
      _boxes,
    );
    if (moved && mounted) {
      _changed = true;
      await _loadBoxes();
      final res = await api.get('/decks/list', params: {'type': 'mine'});
      if (!mounted) return;
      final mine = (res.data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
      for (final d in mine) {
        if (d.id == widget.deck.id) {
          setState(() {
            _boxId = d.boxId;
            _boxName = d.boxName;
          });
          break;
        }
      }
    }
  }

  Future<void> _saveDetails() async {
    if (_title.text.trim().isEmpty) {
      showTgSnack(context, 'Deck title can\'t be empty');
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().post('/decks/update', {
        'deck_id': widget.deck.id,
        'title': _title.text.trim(),
        'subject': _subject.text.trim(),
        'exam': _exam,
        'is_public': _isPublic ? 1 : 0,
        'box_id': _boxId,
      });
      ApiService.decksChanged.value++;
      if (!mounted) return;
      showTgSnack(context, 'Deck saved');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _editCard(CardModel card) async {
    final result = await showModalBottomSheet<_CardEditResult>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _EditCardSheet(card: card),
    );
    if (result == null || !mounted) return;
    _changed = true;
    setState(() {
      if (result.deleted) {
        _cards.removeWhere((c) => c.id == card.id);
      } else {
        _cards = [
          for (final c in _cards)
            c.id == card.id
                ? CardModel(id: c.id, deckId: c.deckId, question: result.question!, answer: result.answer!,
                    difficulty: c.difficulty)
                : c,
        ];
      }
    });
    ApiService.decksChanged.value++;
  }

  Future<void> _addCard() async {
    if (_cards.length >= kMaxCardsPerDeck) {
      showTgSnack(context, 'Deck limit reached ($kMaxCardsPerDeck cards max). Create another deck in your Box.');
      return;
    }
    final added = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => AddCardSheet(deckId: widget.deck.id, currentCount: _cards.length),
    );
    if (added == true) {
      _changed = true;
      ApiService.decksChanged.value++;
      _loadCards();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          title: const Text('Edit deck'),
          actions: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _saving
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: SizedBox(width: 22, height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
                    )
                  : IconButton(
                      key: ValueKey(_detailsDirty),
                      icon: const Icon(Icons.check),
                      tooltip: 'Save deck details',
                      onPressed: _detailsDirty ? _saveDetails : null,
                    ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Container(
              color: c.surface,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                children: [
                  TextField(
                    controller: _title,
                    textCapitalization: TextCapitalization.sentences,
                    style: tgStyle(16),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Deck title'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _subject,
                    textCapitalization: TextCapitalization.sentences,
                    style: tgStyle(16),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Subject / note'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TgSection(
              children: [
                TgSettingsRow(
                  icon: Icons.school_outlined,
                  title: 'Exam',
                  value: _exam,
                  onTap: () async {
                    final v = await pickExam(context, _exam);
                    if (v != null) setState(() => _exam = v);
                  },
                ),
                TgSettingsRow(
                  icon: Icons.folder_outlined,
                  title: 'Box (folder)',
                  value: _boxName ?? 'None',
                  onTap: _pickBox,
                ),
                TgSettingsRow(
                  icon: Icons.public,
                  title: 'Public deck',
                  showDivider: false,
                  onTap: () => setState(() => _isPublic = !_isPublic),
                  trailing: Switch(value: _isPublic, onChanged: (v) => setState(() => _isPublic = v)),
                ),
              ],
            ),
            if (_detailsDirty)
              const FadeSlideIn(child: TgFootnote('Tap ✓ at the top to save the deck details.')),
            const SizedBox(height: 12),
            _cardsSection(),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          heroTag: 'fab-deck-edit',
          onPressed: _addCard,
          tooltip: 'Add card',
          child: const Icon(Icons.add),
        ),
      ),
    );
  }

  Widget _cardsSection() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TgInlineError(_error!),
          TextButton(onPressed: _loadCards, child: const Text('Try again')),
        ]),
      );
    }
    if (_cards.isEmpty) {
      return const TgFootnote(
        'No cards yet. Tap + to add cards — you can add new cards anytime up to $kMaxCardsPerDeck cards per deck.',
      );
    }
    final atLimit = _cards.length >= kMaxCardsPerDeck;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (_cards.length / kMaxCardsPerDeck).clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: context.tg.divider,
              valueColor: AlwaysStoppedAnimation(atLimit ? kWarning : kPrimary),
            ),
          ),
        ),
        TgSection(
          header: '${_cards.length} / $kMaxCardsPerDeck cards · tap a card to edit, + to add anytime',
          children: [
        for (var i = 0; i < _cards.length; i++)
          FadeSlideIn(
            key: ValueKey('card-${_cards[i].id}'),
            delay: Duration(milliseconds: 25 * (i < 12 ? i : 12)),
            child: InkWell(
              onTap: () => _editCard(_cards[i]),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                decoration: BoxDecoration(
                  border: i != _cards.length - 1
                      ? Border(bottom: BorderSide(color: context.tg.divider, width: 0.7))
                      : null,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text('${i + 1}.', style: tgStyle(15, w: FontWeight.w500, color: kPrimary)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_cards[i].question,
                              maxLines: 3, overflow: TextOverflow.ellipsis,
                              style: tgStyle(15, w: FontWeight.w500, height: 1.35)),
                          const SizedBox(height: 4),
                          Text(_cards[i].answer,
                              maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: tgStyle(14, color: context.tg.sub, height: 1.35)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 6, top: 2),
                      child: Icon(Icons.edit_outlined, size: 18, color: context.tg.hint),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
      ],
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    super.dispose();
  }
}

class _CardEditResult {
  final bool deleted;
  final String? question;
  final String? answer;
  const _CardEditResult.deleted() : deleted = true, question = null, answer = null;
  const _CardEditResult.updated(this.question, this.answer) : deleted = false;
}

class _EditCardSheet extends StatefulWidget {
  final CardModel card;
  const _EditCardSheet({required this.card});

  @override
  State<_EditCardSheet> createState() => _EditCardSheetState();
}

class _EditCardSheetState extends State<_EditCardSheet> {
  late final _question = TextEditingController(text: widget.card.question);
  late final _answer = TextEditingController(text: widget.card.answer);
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final q = _question.text.trim();
    final a = _answer.text.trim();
    if (q.isEmpty || a.isEmpty) {
      setState(() => _error = 'Enter both a question and an answer');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<ApiService>().post('/cards/update', {'card_id': widget.card.id, 'question': q, 'answer': a});
      if (mounted) Navigator.pop(context, _CardEditResult.updated(q, a));
    } catch (e) {
      setState(() {
        _busy = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  Future<void> _delete() async {
    final ok = await confirmTg(context,
        title: 'Delete card', message: 'Delete this card? This can\'t be undone.', confirmLabel: 'Delete', danger: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<ApiService>().post('/cards/delete', {'card_id': widget.card.id});
      if (mounted) Navigator.pop(context, const _CardEditResult.deleted());
    } catch (e) {
      setState(() {
        _busy = false;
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
              Text('Edit card', style: tgStyle(19, w: FontWeight.w500)),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    TextField(
                      controller: _question,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      style: tgStyle(16),
                      decoration: const InputDecoration(labelText: 'Question'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _answer,
                      minLines: 1,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.sentences,
                      style: tgStyle(16),
                      decoration: InputDecoration(labelText: 'Answer', errorText: _error, errorMaxLines: 3),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : _delete,
                    style: TextButton.styleFrom(foregroundColor: kDanger),
                    icon: const Icon(Icons.delete_outline, size: 20),
                    label: const Text('Delete'),
                  ),
                  const Spacer(),
                  TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
                  TextButton(
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Save'),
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
    _question.dispose();
    _answer.dispose();
    super.dispose();
  }
}
