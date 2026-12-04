import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../widgets/flashcard_widget.dart';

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
    final res = await context
        .read<ApiService>()
        .get('/cards/list', params: {'deck_id': widget.deck.id});
    setState(() {
      _cards =
          (res.data['data'] as List).map((j) => CardModel.fromJson(j)).toList();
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
      appBar: AppBar(
        title: Text(widget.deck.title),
        actions: [
          if (!_done && _cards.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text('${_index + 1} / ${_cards.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _cards.isEmpty
              ? const Center(child: Text('No cards in this deck yet.'))
              : _done
                  ? _ResultView(known: _known, total: _cards.length,
                      onRestart: () => setState(() {
                        _index = 0;
                        _known = 0;
                        _done = false;
                      }))
                  : Column(
                      children: [
                        LinearProgressIndicator(
                          value: _index / _cards.length,
                          backgroundColor: Colors.grey.shade200,
                          color: const Color(0xFF6C63FF),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: FlashcardWidget(card: _cards[_index]),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _next(false),
                                  icon: const Icon(Icons.close, color: Colors.red),
                                  label: const Text('Unknown',
                                      style: TextStyle(color: Colors.red)),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _next(true),
                                  icon: const Icon(Icons.check),
                                  label: const Text('Known'),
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

class _ResultView extends StatelessWidget {
  final int known;
  final int total;
  final VoidCallback onRestart;

  const _ResultView(
      {required this.known, required this.total, required this.onRestart});

  @override
  Widget build(BuildContext context) {
    final pct = total > 0 ? (known / total * 100).round() : 0;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$pct%',
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      color: const Color(0xFF6C63FF),
                      fontWeight: FontWeight.bold,
                    )),
            const SizedBox(height: 8),
            Text('$known out of $total cards known',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: onRestart,
              icon: const Icon(Icons.replay),
              label: const Text('Practice Again'),
            ),
          ],
        ),
      ),
    );
  }
}
