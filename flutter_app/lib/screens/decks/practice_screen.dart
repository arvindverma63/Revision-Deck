import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../widgets/flashcard_widget.dart';
import '../../app_theme.dart';

class PracticeScreen extends StatefulWidget {
  final DeckModel deck;

  const PracticeScreen({super.key, required this.deck});

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  List<CardModel> _cards = [];
  int _index = 0;
  int _known = 0;
  bool _loading = true;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _loadCards();
  }

  Future<void> _loadCards() async {
    final res = await context.read<ApiService>().get('/cards/list',
        params: {'deck_id': widget.deck.id});
    setState(() {
      _cards = (res.data['data'] as List).map((j) => CardModel.fromJson(j)).toList();
      _loading = false;
    });
  }

  void _next(bool known) {
    if (known) _known++;
    if (_index + 1 >= _cards.length) {
      setState(() => _done = true);
    } else {
      setState(() => _index++);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(widget.deck.title),
        actions: [
          if (!_done && _cards.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: kBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kDivider),
                  ),
                  child: Text('${_index + 1} / ${_cards.length}',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: kText)),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _cards.isEmpty
              ? _EmptyDeck()
              : _done
                  ? _ResultView(
                      known: _known,
                      total: _cards.length,
                      deckTitle: widget.deck.title,
                      onRestart: () => setState(() {
                        _index = 0;
                        _known = 0;
                        _done  = false;
                      }),
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 10),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (_index + 1) / _cards.length,
                              minHeight: 4,
                              backgroundColor: kDivider,
                              valueColor:
                                  const AlwaysStoppedAnimation<Color>(kPrimary),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: FlashcardWidget(card: _cards[_index]),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _next(false),
                                  icon: const Icon(Icons.close_rounded,
                                      color: kDanger, size: 18),
                                  label: const Text('Unknown',
                                      style: TextStyle(color: kDanger)),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: kDanger),
                                    minimumSize: const Size(0, 48),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _next(true),
                                  icon: const Icon(Icons.check_rounded, size: 18),
                                  label: const Text('Known'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: kSuccess,
                                    minimumSize: const Size(0, 48),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
    );
  }
}

class _EmptyDeck extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(
              color: kPrimary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.layers_outlined, size: 36, color: kPrimary),
          ),
          const SizedBox(height: 14),
          Text('No cards yet',
              style: GoogleFonts.inter(
                  fontSize: 16, fontWeight: FontWeight.w600, color: kText)),
          const SizedBox(height: 6),
          Text('Add cards to this deck to start practising',
              style: GoogleFonts.inter(fontSize: 13, color: kSub)),
        ],
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  final int known;
  final int total;
  final String deckTitle;
  final VoidCallback onRestart;

  const _ResultView({
    required this.known,
    required this.total,
    required this.deckTitle,
    required this.onRestart,
  });

  @override
  Widget build(BuildContext context) {
    final pct = total > 0 ? (known / total * 100).round() : 0;
    final color = pct >= 70 ? kSuccess : pct >= 50 ? kWarning : kDanger;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withOpacity(0.1),
                border: Border.all(color: color.withOpacity(0.3), width: 3),
              ),
              alignment: Alignment.center,
              child: Text('$pct%',
                  style: GoogleFonts.inter(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: color)),
            ),
            const SizedBox(height: 20),
            Text('Session complete!',
                style: GoogleFonts.inter(
                    fontSize: 20, fontWeight: FontWeight.w700, color: kText)),
            const SizedBox(height: 6),
            Text('$known out of $total cards known',
                style: GoogleFonts.inter(fontSize: 14, color: kSub)),
            const SizedBox(height: 32),
            SizedBox(
              width: 200, height: 48,
              child: FilledButton.icon(
                onPressed: onRestart,
                icon: const Icon(Icons.replay_rounded, size: 18),
                label: const Text('Practice Again'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
