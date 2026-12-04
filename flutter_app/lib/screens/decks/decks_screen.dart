import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import 'create_deck_screen.dart';
import 'practice_screen.dart';

class DecksScreen extends StatefulWidget {
  const DecksScreen({super.key});

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends State<DecksScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<DeckModel> _myDecks = [];
  List<DeckModel> _publicDecks = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadDecks();
  }

  Future<void> _loadDecks() async {
    setState(() => _loading = true);
    try {
      final api = context.read<ApiService>();
      final mine = await api.get('/decks/list', params: {'type': 'mine'});
      final pub = await api.get('/decks/list', params: {'type': 'public'});

      setState(() {
        _myDecks = (mine.data['data'] as List)
            .map((j) => DeckModel.fromJson(j))
            .toList();
        _publicDecks = (pub.data['data'] as List)
            .map((j) => DeckModel.fromJson(j))
            .toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteDeck(DeckModel deck) async {
    await context.read<ApiService>().post('/decks/delete', {'deck_id': deck.id});
    _loadDecks();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Decks'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [Tab(text: 'My Decks'), Tab(text: 'Public')],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDecks,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _DeckList(
                  decks: _myDecks,
                  emptyMessage: 'No decks yet. Create your first one!',
                  onTap: (deck) => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => PracticeScreen(deck: deck))),
                  onDelete: _deleteDeck,
                ),
                _DeckList(
                  decks: _publicDecks,
                  emptyMessage: 'No public decks found.',
                  onTap: (deck) => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => PracticeScreen(deck: deck))),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateDeckScreen()),
          );
          _loadDecks();
        },
        icon: const Icon(Icons.add),
        label: const Text('New Deck'),
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}

class _DeckList extends StatelessWidget {
  final List<DeckModel> decks;
  final String emptyMessage;
  final void Function(DeckModel) onTap;
  final void Function(DeckModel)? onDelete;

  const _DeckList({
    required this.decks,
    required this.emptyMessage,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (decks.isEmpty) {
      return Center(
        child: Text(emptyMessage,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.grey,
                )),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: decks.length,
      itemBuilder: (_, i) {
        final deck = decks[i];
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFF6C63FF),
              child: Text(
                deck.exam.isNotEmpty ? deck.exam[0] : 'D',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            title: Text(deck.title),
            subtitle: Text('${deck.exam} • ${deck.cardCount} cards'),
            trailing: onDelete != null
                ? IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => onDelete!(deck),
                  )
                : null,
            onTap: () => onTap(deck),
          ),
        );
      },
    );
  }
}
