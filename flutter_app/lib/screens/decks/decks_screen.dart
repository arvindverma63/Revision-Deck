import 'package:dio/dio.dart' show Response;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../app_theme.dart';
import '../../services/deck_pdf.dart';
import '../../widgets/pro_widgets.dart';
import '../prep/notes_to_deck_screen.dart';
import '../prep/prep_widgets.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/profile_button.dart';
import '../../widgets/animations.dart';
import 'create_deck_screen.dart';
import 'box_detail_screen.dart';
import 'box_sheets.dart';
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
  List<DeckBoxModel> _myBoxes = [];
  List<DeckBoxModel> _publicBoxes = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  int _streak = 0;

  @override
  void initState() {
    super.initState();
    _load();
    ApiService.decksChanged.addListener(_load);
  }

  Future<void> _load() async {
    try {
      final api = context.read<ApiService>();
      // Saved decks appear instantly (and offline); the server's answer replaces them.
      await loadWithCache<List<Response>>(
        api,
        showCached: () => mounted && _loading,
        load: (a) => Future.wait([
          a.get('/decks/list', params: {'type': 'mine'}),
          a.get('/decks/list', params: {'type': 'public'}),
          a.get('/boxes/list', params: {'filter': 'mine'}),
          a.get('/boxes/list', params: {'filter': 'public'}),
        ]),
        apply: (results, _) {
          if (!mounted) return;
          setState(() {
            _mine = (results[0].data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
            _public = (results[1].data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
            _myBoxes = (results[2].data['data'] as List).map((j) => DeckBoxModel.fromJson(j)).toList();
            _publicBoxes = (results[3].data['data'] as List).map((j) => DeckBoxModel.fromJson(j)).toList();
            _error = null;
            _loading = false;
          });
        },
      );
      if (!mounted) return;
      // Streak for the overview card; cached by ApiService, failures are non-fatal.
      api.me().then((me) {
        if (mounted) setState(() => _streak = (me['streak'] as num?)?.toInt() ?? 0);
      }).catchError((_) {});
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
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => PracticeScreen(deck: deck, canEdit: mine)),
    );
    _load();
  }

  Future<void> _newDeck() async {
    final created = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateDeckScreen()),
    );
    if (created == true) _reload();
  }

  Future<void> _newBox() async {
    final created = await showCreateOrEditBoxSheet(context, availableDecks: _mine);
    if (created != null && mounted) {
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Folder "${created.name}" created'),
        action: SnackBarAction(label: 'Open', onPressed: () => _openBox(created)),
      ));
    }
  }

  Future<void> _openBox(DeckBoxModel box) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BoxDetailScreen(boxId: box.id, initialBox: box)),
    );
    _load();
  }

  Future<void> _moveToBox(DeckModel deck) async {
    final moved = await showMoveDeckToBoxSheet(context, deck, _myBoxes);
    if (moved) _load();
  }

  void _showNewDeckOptions() {
    showTgActions(context, title: 'Create new', actions: [
      TgAction(Icons.auto_awesome, 'Generate with AI', _openAiBuilder,
          subtitle: 'From a topic or your notes. Once, daily or weekly'),
      TgAction(Icons.document_scanner_outlined, 'From photo or PDF notes', () async {
        await Navigator.of(context, rootNavigator: true)
            .push(MaterialPageRoute(builder: (_) => const NotesToDeckScreen()));
        _load();
      }, subtitle: 'Snap your notes and AI writes the cards'),
      TgAction(Icons.edit_note, 'New deck', _newDeck, subtitle: 'Write your own questions and answers'),
      TgAction(Icons.create_new_folder_outlined, 'New subject box', _newBox,
          subtitle: 'A shareable folder to group related decks'),
      TgAction(Icons.folder_shared_outlined, 'Open a shared box', () => showOpenSharedBoxDialog(context),
          subtitle: 'Paste a link or code from a friend'),
    ]);
  }

  Future<void> _openAiBuilder() async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const DeckBuilderScreen()),
    );
    _load();
  }

  void _showDeckActions(DeckModel deck) {
    showTgActions(context, title: deck.title, actions: [
      TgAction(Icons.play_circle_outline, 'Practise', () => _openDeck(deck, mine: true)),
      TgAction(
        Icons.edit_outlined,
        'Edit / add cards (${deck.cardCount}/$kMaxCardsPerDeck)',
        () async {
          await Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(builder: (_) => DeckEditScreen(deck: deck)),
          );
          _load();
        },
      ),
      TgAction(
        Icons.drive_file_move_outlined,
        (deck.boxName ?? '').isNotEmpty ? 'Box: ${deck.boxName} (Move)' : 'Put in a box (folder)',
        () => _moveToBox(deck),
      ),
      TgAction(Icons.picture_as_pdf_outlined, isProUser ? 'Export as PDF' : 'Export as PDF  (Pro)',
          () => exportDeckPdf(context, deck.id)),
      TgAction(Icons.history, 'Practice history', () {
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(builder: (_) => PracticeHistoryScreen(deck: deck)),
        );
      }),
      TgAction(Icons.delete_outline, 'Delete deck', () => _deleteDeck(deck), danger: true),
    ]);
  }

  Future<void> _deleteBox(DeckBoxModel box) async {
    final ok = await confirmTg(
      context,
      title: 'Delete box',
      message: 'Delete "${box.name}"? Decks inside will stay safe in My decks.',
      confirmLabel: 'Delete box',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await context.read<ApiService>().post('/boxes/delete', {'box_id': box.id});
      if (mounted) {
        showTgSnack(context, 'Box deleted');
        _load();
      }
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _cloneBox(DeckBoxModel box) async {
    try {
      final res = await context.read<ApiService>().post('/boxes/clone', {
        'box_id': box.id,
        if (box.shareCode.isNotEmpty) 'share_code': box.shareCode,
      });
      final saved = DeckBoxModel.fromJson(res.data['data'] as Map<String, dynamic>);
      if (mounted) {
        showTgSnack(context, 'Saved "${saved.name}" to My decks');
        _load();
      }
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  void _showBoxActions(DeckBoxModel box) {
    showBoxOptionsSheet(
      context,
      box,
      onOpen: () => _openBox(box),
      onAddDeck: box.isOwner
          ? () async {
              final created = await Navigator.of(context, rootNavigator: true).push<bool>(
                MaterialPageRoute(
                  builder: (_) => CreateDeckScreen(
                    initialBoxId: box.id,
                    initialSubject: box.subject,
                    initialExam: box.exam.isNotEmpty ? box.exam : 'GATE',
                  ),
                ),
              );
              if (created == true) _load();
            }
          : null,
      onEdit: box.isOwner
          ? () async {
              final updated = await showCreateOrEditBoxSheet(context, existing: box);
              if (updated != null) _load();
            }
          : null,
      onClone: !box.isOwner ? () => _cloneBox(box) : null,
      onDelete: box.isOwner ? () => _deleteBox(box) : null,
    );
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

  List<DeckBoxModel> _filterBoxes(List<DeckBoxModel> boxes) {
    if (_query.isEmpty) return boxes;
    final q = _query.toLowerCase();
    return boxes
        .where((b) =>
            b.name.toLowerCase().contains(q) ||
            b.subject.toLowerCase().contains(q) ||
            b.exam.toLowerCase().contains(q) ||
            b.creatorName.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TgSearchAppBar(
        leading: const TgProfileButton(),
        title: 'RevisionDeck',
        hint: 'Search boxes & decks',
        onSearch: (q) => setState(() => _query = q.trim()),
        actions: [
          IconButton(
            icon: const Icon(Icons.school_outlined),
            tooltip: 'Exam prep',
            onPressed: () => openPrepTool(context, () => const PrepHubScreen()),
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Practice history',
            onPressed: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => const PracticeHistoryScreen()),
            ),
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
    final allDecks = mine ? _mine : _public;
    final allBoxes = mine ? _myBoxes : _publicBoxes;
    final deckItems = _filter(allDecks);
    final boxItems = _filterBoxes(allBoxes);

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
    } else if (allDecks.isEmpty && allBoxes.isEmpty) {
      content = TgScrollFill(
        child: mine
            ? Column(
                children: [
                  const PrepStrip(),
                  const SizedBox(height: 48),
                  TgEmptyState(
                    icon: Icons.style_outlined,
                    title: 'No decks or boxes yet',
                    message: 'Create a subject Box to group decks, add cards (up to $kMaxCardsPerDeck/deck), or generate with AI.',
                    actionLabel: 'Create',
                    onAction: _showNewDeckOptions,
                  ),
                ],
              )
            : const TgEmptyState(
                icon: Icons.public,
                title: 'No community boxes or decks yet',
                message: 'Public boxes and decks shared by other students will show up here.',
              ),
      );
    } else if (deckItems.isEmpty && boxItems.isEmpty) {
      content = TgScrollFill(
        child: TgEmptyState(icon: Icons.search_off, title: 'No results', message: 'Nothing matches "$_query".'),
      );
    } else {
      content = FadeSlideIn(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: 92 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (mine && _query.isEmpty) const PrepStrip(),
            if (mine && _query.isEmpty && allDecks.isNotEmpty) _overview(allDecks),
            if (boxItems.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 6),
                child: Row(
                  children: [
                    const Icon(Icons.folder_outlined, size: 17, color: kPrimary),
                    const SizedBox(width: 6),
                    Text(
                      mine ? 'Subject boxes (${boxItems.length})' : 'Community boxes (${boxItems.length})',
                      style: tgStyle(13.5, w: FontWeight.w600, color: kPrimary),
                    ),
                    const Spacer(),
                    if (mine)
                      TextButton.icon(
                        onPressed: _newBox,
                        icon: const Icon(Icons.add, size: 17),
                        label: const Text('New box'),
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      ),
                  ],
                ),
              ),
              for (var i = 0; i < boxItems.length; i++) _buildBoxRow(boxItems[i], mine: mine, isLast: i == boxItems.length - 1),
              const SizedBox(height: 8),
            ],
            if (deckItems.isNotEmpty) ...[
              if (boxItems.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Text(
                    mine ? 'All decks (${deckItems.length})' : 'Community decks (${deckItems.length})',
                    style: tgStyle(13.5, w: FontWeight.w600, color: kPrimary),
                  ),
                ),
              for (var i = 0; i < deckItems.length; i++) _buildDeckRow(deckItems[i], mine: mine, isLast: i == deckItems.length - 1),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(color: kPrimary, onRefresh: _load, child: content);
  }

  /// Progress summary + one-tap resume of the most recently practised deck.
  Widget _overview(List<DeckModel> decks) {
    final c = context.tg;
    final cards = decks.fold<int>(0, (s, d) => s + d.cardCount);
    final practised = decks.where((d) => d.lastPracticedAt != null).toList()
      ..sort((a, b) => b.lastPracticedAt!.compareTo(a.lastPracticedAt!));
    final resume = practised.isNotEmpty ? practised.first : decks.firstWhere((d) => d.cardCount > 0, orElse: () => decks.first);

    Widget stat(IconData icon, Color color, String value, String label) => Expanded(
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, maxLines: 1, style: tgStyle(16.5, w: FontWeight.w600, color: c.text)),
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(12, color: c.sub)),
                  ],
                ),
              ),
            ],
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.divider),
          boxShadow: c.isDark
              ? null
              : [BoxShadow(color: const Color(0xFF1E5D94).withValues(alpha: 0.06), blurRadius: 14, offset: const Offset(0, 4))],
        ),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                stat(Icons.local_fire_department_rounded, kWarning, '$_streak', 'day streak'),
                stat(Icons.style_rounded, kPrimary, '${decks.length}', decks.length == 1 ? 'deck' : 'decks'),
                stat(Icons.layers_rounded, kSuccess, '$cards', 'cards'),
              ],
            ),
            const SizedBox(height: 12),
            Material(
              color: kPrimary.withValues(alpha: c.isDark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: resume.cardCount > 0 ? () => _openDeck(resume, mine: true) : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(
                    children: [
                      const Icon(Icons.play_circle_fill_rounded, color: kPrimary, size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(practised.isNotEmpty ? 'Continue practising' : 'Start practising',
                                style: tgStyle(12, w: FontWeight.w500, color: kPrimary)),
                            const SizedBox(height: 1),
                            Text(resume.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tgStyle(15, w: FontWeight.w600, color: c.text)),
                          ],
                        ),
                      ),
                      Text(
                        resume.lastScore != null ? 'Last ${resume.lastScore}%' : '${resume.cardCount} cards',
                        style: tgStyle(12.5, color: c.sub),
                      ),
                      Icon(Icons.chevron_right, color: c.hint),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBoxRow(DeckBoxModel b, {required bool mine, required bool isLast}) {
    final accent = examColors(b.exam)[0];
    final parts = [
      if (b.subject.isNotEmpty) b.subject,
      if (b.exam.isNotEmpty) b.exam,
      '${b.deckCount} ${b.deckCount == 1 ? 'deck' : 'decks'}',
      if (!mine && b.creatorName.isNotEmpty) 'by ${b.creatorName}',
    ];
    return TgListRow(
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          b.isPublic ? Icons.folder_shared_outlined : Icons.folder_outlined,
          color: accent,
          size: 26,
        ),
      ),
      title: b.name,
      titleIcon: b.isPublic ? Icons.public : Icons.link,
      meta: '${b.totalCards} cards',
      subtitle: parts.where((p) => p.isNotEmpty).join(' · '),
      trailingCenter: IconButton(
        icon: Icon(Icons.more_vert, color: context.tg.hint, size: 22),
        tooltip: 'Box link & options',
        onPressed: () => _showBoxActions(b),
      ),
      showDivider: !isLast,
      onTap: () => _openBox(b),
      onLongPress: () => _showBoxActions(b),
    );
  }

  Widget _buildDeckRow(DeckModel d, {required bool mine, required bool isLast}) {
    final practised = d.lastPracticedAt;
    final parts = [
      if (practised != null)
        'Practised ${_ago(practised)}${d.lastScore != null ? ' · ${d.lastScore}%' : ''}'
      else ...[
        d.exam,
        if (d.subject.isNotEmpty) d.subject,
      ],
      if ((d.boxName ?? '').isNotEmpty) 'Box: ${d.boxName}',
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
      showDivider: !isLast,
      onTap: () => _openDeck(d, mine: mine),
      onLongPress: mine ? () => _showDeckActions(d) : null,
    );
  }

  @override
  void dispose() {
    ApiService.decksChanged.removeListener(_load);
    _tabs.dispose();
    super.dispose();
  }
}
