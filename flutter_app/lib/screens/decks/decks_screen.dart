import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../app_theme.dart';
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
      final pub  = await api.get('/decks/list', params: {'type': 'public'});
      setState(() {
        _myDecks     = (mine.data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
        _publicDecks = (pub.data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
        _loading     = false;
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
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Decks'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [Tab(text: 'My Decks'), Tab(text: 'Community')],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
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
                  emptyMessage: 'No decks yet.\nCreate your first one!',
                  emptyIcon: Icons.layers_outlined,
                  onTap: (d) => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => PracticeScreen(deck: d))),
                  onDelete: _deleteDeck,
                ),
                _DeckList(
                  decks: _publicDecks,
                  emptyMessage: 'No public decks yet.',
                  emptyIcon: Icons.public_outlined,
                  onTap: (d) => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => PracticeScreen(deck: d))),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(context,
              MaterialPageRoute(builder: (_) => const CreateDeckScreen()));
          _loadDecks();
        },
        icon: const Icon(Icons.add),
        label: const Text('New Deck'),
        backgroundColor: kPrimary,
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}

// ─── Deck color map ────────────────────────────────────────────────────────────
const _kExamColors = {
  'JEE':  [Color(0xFF4FACFE), Color(0xFF00F2FE)],
  'GATE': [Color(0xFF43E97B), Color(0xFF38F9D7)],
  'UPSC': [Color(0xFFF093FB), Color(0xFFF5576C)],
  'NEET': [Color(0xFFFA709A), Color(0xFFFEE140)],
  'SSC':  [Color(0xFFF6D365), Color(0xFFFDA085)],
  'CA':   [Color(0xFF667EEA), Color(0xFF764BA2)],
};

List<Color> _examGradient(String exam) =>
    _kExamColors[exam] ?? [kPrimary, const Color(0xFF56A0F5)];

// ─── Deck list ─────────────────────────────────────────────────────────────────
class _DeckList extends StatelessWidget {
  final List<DeckModel> decks;
  final String emptyMessage;
  final IconData emptyIcon;
  final void Function(DeckModel) onTap;
  final void Function(DeckModel)? onDelete;

  const _DeckList({
    required this.decks,
    required this.emptyMessage,
    required this.emptyIcon,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (decks.isEmpty) {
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
              child: Icon(emptyIcon, size: 36, color: kPrimary),
            ),
            const SizedBox(height: 14),
            Text(emptyMessage,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 14, color: kSub, height: 1.5)),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: decks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final deck = decks[i];
        final grad = _examGradient(deck.exam);
        return _DeckCard(
          deck: deck,
          gradColors: grad,
          onTap: () => onTap(deck),
          onDelete: onDelete != null ? () => onDelete!(deck) : null,
        );
      },
    );
  }
}

class _DeckCard extends StatelessWidget {
  final DeckModel deck;
  final List<Color> gradColors;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _DeckCard({
    required this.deck,
    required this.gradColors,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 70,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: gradColors,
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: gradColors.map((c) => c.withOpacity(0.2)).toList(),
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                deck.exam.isNotEmpty ? deck.exam[0] : 'D',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: gradColors.first),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(deck.title,
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: kText)),
                    const SizedBox(height: 3),
                    Text('${deck.exam}  •  ${deck.cardCount} cards',
                        style: GoogleFonts.inter(fontSize: 12, color: kSub)),
                  ],
                ),
              ),
            ),
            if (onDelete != null)
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded,
                    size: 18, color: kDanger),
                onPressed: onDelete,
              )
            else
              const Icon(Icons.chevron_right, color: kSub, size: 20),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
