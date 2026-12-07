import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/animations.dart';
import 'create_deck_screen.dart';
import 'deck_edit_screen.dart';
import '../history/practice_history_screen.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../ai/deck_builder_screen.dart';
import '../notifications/notifications_screen.dart';
import 'practice_screen.dart';

class DecksScreen extends StatefulWidget {
  const DecksScreen({super.key});

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends State<DecksScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<DeckModel> _mine = [];
  List<DeckModel> _public = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
    ApiService.decksChanged.addListener(_load);
  }

  Future<void> _load() async {
    try {
      final api = context.read<ApiService>();
      final results = await Future.wait([
        api.get('/decks/list', params: {'type': 'mine'}),
        api.get('/decks/list', params: {'type': 'public'}),
      ]);
      if (!mounted) return;
      setState(() {
        _mine = (results[0].data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
        _public = (results[1].data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
        _error = null;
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

  void _reload() {
    setState(() => _loading = true);
    _load();
  }

  Future<void> _openDeck(DeckModel deck, {required bool mine}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PracticeScreen(deck: deck, canEdit: mine)),
    );
    _load();
  }

  Future<void> _newDeck() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateDeckScreen()),
    );
    if (created == true) _reload();
  }

  void _showNewDeckOptions() {
    showTgActions(context, title: 'New deck', actions: [
      TgAction(Icons.auto_awesome, 'Generate with AI (once, daily or weekly)', () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const DeckBuilderScreen()));
        _load();
      }),
      TgAction(Icons.edit_note, 'Create manually', _newDeck),
    ]);
  }

  void _showDeckActions(DeckModel deck) {
    showTgActions(context, title: deck.title, actions: [
      TgAction(Icons.play_circle_outline, 'Practise', () => _openDeck(deck, mine: true)),
      TgAction(Icons.history, 'Practice history', () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => PracticeHistoryScreen(deck: deck)));
      }),
      TgAction(Icons.edit_outlined, 'Edit deck and cards', () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => DeckEditScreen(deck: deck)));
        _load();
      }),
      TgAction(Icons.delete_outline, 'Delete deck', () => _deleteDeck(deck), danger: true),
    ]);
  }

  Future<void> _deleteDeck(DeckModel deck) async {
    final ok = await confirmTg(
      context,
      title: 'Delete deck',
      message: 'Delete "${deck.title}" and all its cards? This can\'t be undone.',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await context.read<ApiService>().post('/decks/delete', {'deck_id': deck.id});
      if (!mounted) return;
      setState(() => _mine.removeWhere((d) => d.id == deck.id));
      showTgSnack(context, 'Deck deleted');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  static String _ago(DateTime t) {
    final label = timeAgo(t);
    return label == 'now' ? 'just now' : (label.contains('/') ? 'on $label' : '$label ago');
  }

  List<DeckModel> _filter(List<DeckModel> decks) {
    if (_query.isEmpty) return decks;
    final q = _query.toLowerCase();
    return decks
        .where((d) =>
            d.title.toLowerCase().contains(q) ||
            d.subject.toLowerCase().contains(q) ||
            d.exam.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TgSearchAppBar(
        title: 'RevisionDeck',
        hint: 'Search decks',
        onSearch: (q) => setState(() => _query = q.trim()),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Practice history',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PracticeHistoryScreen())),
          ),
          const NotificationBell(),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: 'My decks${_mine.isNotEmpty ? '  ${_mine.length}' : ''}'),
            const Tab(text: 'Community'),
          ],
        ),
      ),
      body: _loading
          ? const TgSkeletonList(square: true)
          : TabBarView(
              controller: _tabs,
              children: [_buildList(mine: true), _buildList(mine: false)],
            ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: (MediaQuery.paddingOf(context).bottom - MediaQuery.viewPaddingOf(context).bottom)
              .clamp(0.0, 120.0),
        ),
        child: FloatingActionButton(
          heroTag: 'fab-decks',
          onPressed: _showNewDeckOptions,
          tooltip: 'New deck',
          child: const Icon(Icons.add),
        ),
      ),
    );
  }

  Widget _buildList({required bool mine}) {
    Widget content;
    final all = mine ? _mine : _public;
    final items = _filter(all);

    if (_error != null) {
      content = TgScrollFill(
        child: TgEmptyState(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load decks",
          message: _error,
          actionLabel: 'Try again',
          onAction: _reload,
        ),
      );
    } else if (all.isEmpty) {
      content = TgScrollFill(
        child: mine
            ? TgEmptyState(
                icon: Icons.style_outlined,
                title: 'No decks yet',
                message: 'Create a deck and add flashcards, or let the AI Tutor make one from your notes.',
                actionLabel: 'Create deck',
                onAction: _showNewDeckOptions,
              )
            : const TgEmptyState(
                icon: Icons.public,
                title: 'No community decks yet',
                message: 'Public decks shared by other students will show up here.',
              ),
      );
    } else if (items.isEmpty) {
      content = TgScrollFill(
        child: TgEmptyState(icon: Icons.search_off, title: 'No results', message: 'No decks match "$_query".'),
      );
    } else {
      content = FadeSlideIn(child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: 92 + MediaQuery.paddingOf(context).bottom),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final d = items[i];
          final practised = d.lastPracticedAt;
          final parts = [
            if (practised != null)
              'Practised ${_ago(practised)}${d.lastScore != null ? ' · ${d.lastScore}%' : ''}'
            else ...[
              d.exam,
              if (d.subject.isNotEmpty) d.subject,
            ],
            if (!mine && (d.creatorName ?? '').isNotEmpty) 'by ${d.creatorName}',
          ];
          return TgListRow(
            leading: TgAvatar(
              name: d.title,
              square: true,
              colors: examColors(d.exam),
              label: d.exam == 'Other' || d.exam.isEmpty ? null : d.exam,
            ),
            title: d.title,
            titleIcon: mine && d.isPublic ? Icons.public : null,
            meta: '${d.cardCount} ${d.cardCount == 1 ? 'card' : 'cards'}',
            subtitle: parts.where((p) => p.isNotEmpty).join(' · '),
            trailingCenter: mine
                ? IconButton(
                    icon: Icon(Icons.more_vert, color: context.tg.hint, size: 22),
                    tooltip: 'More',
                    onPressed: () => _showDeckActions(d),
                  )
                : null,
            showDivider: i != items.length - 1,
            onTap: () => _openDeck(d, mine: mine),
            onLongPress: mine ? () => _showDeckActions(d) : null,
          );
        },
      ));
    }

    return RefreshIndicator(color: kPrimary, onRefresh: _load, child: content);
  }

  @override
  void dispose() {
    ApiService.decksChanged.removeListener(_load);
    _tabs.dispose();
    super.dispose();
  }
}
