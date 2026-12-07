import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/deck_model.dart';
import '../../services/api_service.dart';
import '../../widgets/animations.dart';
import '../../widgets/tg_widgets.dart';
import '../groups/group_info_screen.dart' show shareInviteText;
import '../history/practice_history_screen.dart';
import 'box_sheets.dart';
import 'create_deck_screen.dart';
import 'deck_edit_screen.dart';
import 'practice_screen.dart';

class BoxDetailScreen extends StatefulWidget {
  final int? boxId;
  final String? shareCode;
  final DeckBoxModel? initialBox;

  const BoxDetailScreen({super.key, this.boxId, this.shareCode, this.initialBox})
      : assert(boxId != null || shareCode != null || initialBox != null);

  @override
  State<BoxDetailScreen> createState() => _BoxDetailScreenState();
}

class _BoxDetailScreenState extends State<BoxDetailScreen> {
  DeckBoxModel? _box;
  List<DeckModel> _decks = [];
  bool _loading = true;
  bool _cloning = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _box = widget.initialBox;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final params = <String, dynamic>{};
      final id = _box?.id ?? widget.boxId;
      if (id != null && id > 0) {
        params['box_id'] = id;
      } else if (widget.shareCode != null) {
        params['share_code'] = widget.shareCode;
      }
      final res = await context.read<ApiService>().get('/boxes/detail', params: params);
      final data = res.data['data'] as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _box = DeckBoxModel.fromJson(data['box'] as Map<String, dynamic>);
        _decks = (data['decks'] as List).map((j) => DeckModel.fromJson(j)).toList();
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

  String _sharePayload(DeckBoxModel b) {
    final subjectPart = b.subject.isNotEmpty ? ' (${b.subject})' : '';
    return 'Check out my RevisionDeck Box "${b.name}"$subjectPart — ${b.deckCount} decks, ${b.totalCards} cards!\n'
        'Link: ${b.shareLink}\nShare code: ${b.shareCode}';
  }

  Future<void> _copyLink(DeckBoxModel b) async {
    await Clipboard.setData(ClipboardData(text: b.shareLink));
    if (mounted) showTgSnack(context, 'Box link copied');
  }

  Future<void> _shareBox(DeckBoxModel b) async {
    await shareInviteText(context, _sharePayload(b), subject: 'RevisionDeck Box: ${b.name}');
  }

  Future<void> _editBox() async {
    final box = _box;
    if (box == null) return;
    final updated = await showCreateOrEditBoxSheet(context, existing: box);
    if (updated != null && mounted) {
      setState(() => _box = updated);
    }
  }

  Future<void> _deleteBox() async {
    final box = _box;
    if (box == null) return;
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
      ApiService.decksChanged.value++;
      if (mounted) {
        showTgSnack(context, 'Box deleted');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _cloneBox() async {
    final box = _box;
    if (box == null) return;
    setState(() => _cloning = true);
    try {
      final res = await context.read<ApiService>().post('/boxes/clone', {
        'box_id': box.id,
        if (box.shareCode.isNotEmpty) 'share_code': box.shareCode,
      });
      final saved = DeckBoxModel.fromJson(res.data['data'] as Map<String, dynamic>);
      ApiService.decksChanged.value++;
      if (!mounted) return;
      showTgSnack(context, 'Saved "${saved.name}" to My decks');
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => BoxDetailScreen(boxId: saved.id, initialBox: saved)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _cloning = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _addDeckToBox() async {
    final box = _box;
    if (box == null) return;
    showTgActions(context, title: 'Add deck to ${box.name}', actions: [
      TgAction(Icons.add_box_outlined, 'Create new deck here', () async {
        final created = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => CreateDeckScreen(
              initialBoxId: box.id,
              initialSubject: box.subject,
              initialExam: box.exam.isNotEmpty ? box.exam : 'GATE',
            ),
          ),
        );
        if (created == true) {
          ApiService.decksChanged.value++;
          _load();
        }
      }),
      TgAction(Icons.drive_file_move_outlined, 'Pick from My decks', _pickExistingDecks),
    ]);
  }

  Future<void> _pickExistingDecks() async {
    final box = _box;
    if (box == null) return;
    try {
      final res = await context.read<ApiService>().get('/decks/list', params: {'type': 'mine'});
      final allMine = (res.data['data'] as List).map((j) => DeckModel.fromJson(j)).toList();
      final candidates = allMine.where((d) => d.boxId != box.id).toList();
      if (!mounted) return;
      if (candidates.isEmpty) {
        showTgSnack(context, 'All your decks are already in this box (or create a new deck)');
        return;
      }
      final selected = <int>{};
      final confirm = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.tg.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.72),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TgSheetHandle(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Add decks to ${box.name}', style: tgStyle(18, w: FontWeight.w600)),
                        ),
                        TextButton(
                          onPressed: selected.isEmpty ? null : () => Navigator.pop(ctx, true),
                          child: Text('Add (${selected.length})'),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: ctx.tg.divider),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final d in candidates)
                          CheckboxListTile(
                            value: selected.contains(d.id),
                            onChanged: (v) => setModalState(() {
                              if (v == true) {
                                selected.add(d.id);
                              } else {
                                selected.remove(d.id);
                              }
                            }),
                            title: Text(d.title, style: tgStyle(15.5)),
                            subtitle: Text(
                              [
                                '${d.cardCount}/$kMaxCardsPerDeck cards',
                                if (d.subject.isNotEmpty) d.subject,
                                if ((d.boxName ?? '').isNotEmpty) 'currently in ${d.boxName}',
                              ].join(' · '),
                              style: tgStyle(12.5, color: ctx.tg.sub),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      if (confirm == true && selected.isNotEmpty && mounted) {
        await context.read<ApiService>().post('/boxes/assign_deck', {
          'box_id': box.id,
          'deck_ids': selected.toList(),
        });
        ApiService.decksChanged.value++;
        if (mounted) {
          showTgSnack(context, '${selected.length} deck${selected.length == 1 ? '' : 's'} added to box');
          _load();
        }
      }
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _removeDeckFromBox(DeckModel deck) async {
    try {
      await context.read<ApiService>().post('/boxes/assign_deck', {
        'deck_id': deck.id,
        'box_id': null,
      });
      ApiService.decksChanged.value++;
      if (mounted) {
        showTgSnack(context, 'Removed "${deck.title}" from box');
        _load();
      }
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  void _showDeckMenu(DeckModel deck, DeckBoxModel box) {
    showTgActions(context, title: deck.title, actions: [
      TgAction(Icons.play_circle_outline, 'Practise', () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PracticeScreen(deck: deck, canEdit: box.isOwner, boxCode: box.shareCode),
          ),
        );
        _load();
      }),
      TgAction(Icons.edit_outlined, 'Add / edit cards (${deck.cardCount}/$kMaxCardsPerDeck)', () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => DeckEditScreen(deck: deck)));
        _load();
      }),
      TgAction(Icons.history, 'Practice history', () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => PracticeHistoryScreen(deck: deck)));
      }),
      TgAction(Icons.folder_off_outlined, 'Remove from this box', () => _removeDeckFromBox(deck)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final box = _box;
    final accent = examColors(box?.exam ?? '')[0];

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        title: Text(box?.name ?? 'Subject Box', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (box != null)
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Share box link',
              onPressed: () => _shareBox(box),
            ),
          if (box?.isOwner == true)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'edit') _editBox();
                if (v == 'delete') _deleteBox();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit box')),
                PopupMenuItem(value: 'delete', child: Text('Delete box', style: TextStyle(color: kDanger))),
              ],
            ),
        ],
      ),
      body: _loading && _box == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _box == null
              ? TgEmptyState(
                  icon: Icons.folder_off_outlined,
                  title: 'Couldn\'t open box',
                  message: _error,
                  actionLabel: 'Try again',
                  onAction: _load,
                )
              : RefreshIndicator(
                  color: kPrimary,
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom),
                    children: [
                      if (box != null) _buildHeader(box, accent, c),
                      const SizedBox(height: 12),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: TgInlineError(_error!),
                        ),
                      if (!_loading && _decks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: TgEmptyState(
                            icon: Icons.style_outlined,
                            title: 'No decks in this box yet',
                            message: box?.isOwner == true
                                ? 'Create a new deck or move existing decks here to organise your subject.'
                                : 'The creator hasn\'t added any decks to this box yet.',
                            actionLabel: box?.isOwner == true ? 'Add deck to box' : null,
                            onAction: box?.isOwner == true ? _addDeckToBox : null,
                          ),
                        )
                      else if (_decks.isNotEmpty)
                        TgSection(
                          header: '${_decks.length} ${_decks.length == 1 ? 'deck' : 'decks'} in this box',
                          children: [
                            for (var i = 0; i < _decks.length; i++) _buildDeckRow(_decks[i], box!, i == _decks.length - 1),
                          ],
                        ),
                    ],
                  ),
                ),
      floatingActionButton: box?.isOwner == true
          ? FloatingActionButton.extended(
              heroTag: 'fab-box-add-deck',
              onPressed: _addDeckToBox,
              icon: const Icon(Icons.add),
              label: const Text('Add deck'),
            )
          : null,
    );
  }

  Widget _buildHeader(DeckBoxModel box, Color accent, TgColors c) {
    return Container(
      color: c.surface,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  box.isPublic ? Icons.folder_shared_outlined : Icons.folder_outlined,
                  color: accent,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(box.name, style: tgStyle(19, w: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (box.subject.isNotEmpty) box.subject,
                        if (box.exam.isNotEmpty) box.exam,
                        '${_decks.isNotEmpty ? _decks.length : box.deckCount} decks',
                        '${box.totalCards} cards',
                      ].join(' · '),
                      style: tgStyle(13.5, color: c.sub),
                    ),
                    if (!box.isOwner && box.creatorName.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('Shared by ${box.creatorName}', style: tgStyle(12.5, color: kPrimary)),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (box.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(box.description, style: tgStyle(14, color: c.text, height: 1.35)),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.divider),
            ),
            child: Row(
              children: [
                const Icon(Icons.link, size: 18, color: kPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        box.isPublic ? 'Shareable box link (Community + Link)' : 'Private box share link',
                        style: tgStyle(11.5, w: FontWeight.w500, color: c.sub),
                      ),
                      Text(
                        box.shareLink.isNotEmpty ? box.shareLink : 'Code: ${box.shareCode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tgStyle(13, w: FontWeight.w500, color: kPrimary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy_outlined, size: 19),
                  tooltip: 'Copy link',
                  onPressed: () => _copyLink(box),
                ),
                IconButton(
                  icon: const Icon(Icons.ios_share, size: 19),
                  tooltip: 'Share box',
                  onPressed: () => _shareBox(box),
                ),
              ],
            ),
          ),
          if (!box.isOwner) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton.icon(
                onPressed: _cloning ? null : _cloneBox,
                icon: _cloning
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.download_outlined),
                label: const Text('Save box to My decks'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDeckRow(DeckModel d, DeckBoxModel box, bool isLast) {
    final subtitleParts = [
      if (d.exam.isNotEmpty) d.exam,
      if (d.subject.isNotEmpty) d.subject,
      '${d.cardCount}/$kMaxCardsPerDeck cards',
    ];
    return FadeSlideIn(
      child: TgListRow(
        leading: TgAvatar(
          name: d.title,
          square: true,
          colors: examColors(d.exam),
          label: d.exam == 'Other' || d.exam.isEmpty ? null : d.exam,
        ),
        title: d.title,
        meta: d.lastScore != null ? '${d.lastScore}%' : '${d.cardCount} cards',
        subtitle: subtitleParts.join(' · '),
        trailingCenter: box.isOwner
            ? IconButton(
                icon: Icon(Icons.more_vert, color: context.tg.hint, size: 22),
                tooltip: 'More',
                onPressed: () => _showDeckMenu(d, box),
              )
            : null,
        showDivider: !isLast,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PracticeScreen(deck: d, canEdit: box.isOwner, boxCode: box.shareCode),
            ),
          );
          _load();
        },
        onLongPress: box.isOwner ? () => _showDeckMenu(d, box) : null,
      ),
    );
  }
}
