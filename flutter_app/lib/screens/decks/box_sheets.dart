import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/deck_model.dart';
import '../../services/api_service.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/tg_widgets.dart';
import '../groups/group_info_screen.dart' show shareInviteText;
import 'box_detail_screen.dart';

/// Creates or edits a subject Box folder (and optionally groups existing decks into it).
Future<DeckBoxModel?> showCreateOrEditBoxSheet(
  BuildContext context, {
  DeckBoxModel? existing,
  List<DeckModel> availableDecks = const [],
}) {
  return showModalBottomSheet<DeckBoxModel>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.tg.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _BoxFormSheet(existing: existing, availableDecks: availableDecks),
  );
}

/// Moves a single deck into one of the user's Boxes, creates a new Box, or unfiles it.
Future<bool> showMoveDeckToBoxSheet(
  BuildContext context,
  DeckModel deck,
  List<DeckBoxModel> boxes,
) async {
  final c = context.tg;
  final result = await showModalBottomSheet<int?>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) {
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.72),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: TgSheetHandle()),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Move to box', style: tgStyle(18, w: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(deck.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: tgStyle(13.5, color: c.sub)),
                  ],
                ),
              ),
              Divider(height: 1, color: c.divider),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: kPrimary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.create_new_folder_outlined, color: kPrimary),
                      ),
                      title: Text('Create new box', style: tgStyle(15.5, w: FontWeight.w500, color: kPrimary)),
                      subtitle: Text('Group decks under a new subject folder', style: tgStyle(12.5, color: c.sub)),
                      onTap: () => Navigator.pop(ctx, -1),
                    ),
                    if (deck.boxId != null)
                      ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: c.bg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.folder_off_outlined, color: c.sub),
                        ),
                        title: Text('Remove from current box', style: tgStyle(15.5)),
                        onTap: () => Navigator.pop(ctx, 0),
                      ),
                    for (final b in boxes)
                      ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: (examColors(b.exam)[0]).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            b.isPublic ? Icons.folder_shared_outlined : Icons.folder_outlined,
                            color: examColors(b.exam)[0],
                          ),
                        ),
                        title: Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(15.5)),
                        subtitle: Text(
                          [
                            if (b.subject.isNotEmpty) b.subject,
                            if (b.exam.isNotEmpty) b.exam,
                            '${b.deckCount} ${b.deckCount == 1 ? 'deck' : 'decks'}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tgStyle(12.5, color: c.sub),
                        ),
                        trailing: deck.boxId == b.id ? const Icon(Icons.check, color: kPrimary) : null,
                        onTap: () => Navigator.pop(ctx, b.id),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );

  if (result == null || !context.mounted) return false;

  int? targetBoxId = result;
  if (result == -1) {
    final created = await showCreateOrEditBoxSheet(context);
    if (created == null || !context.mounted) return false;
    targetBoxId = created.id;
  }

  try {
    await context.read<ApiService>().post('/boxes/assign_deck', {
      'deck_id': deck.id,
      'box_id': targetBoxId == 0 ? null : targetBoxId,
    });
    ApiService.decksChanged.value++;
    if (context.mounted) {
      showTgSnack(context, targetBoxId == 0 ? 'Removed from box' : 'Moved to box');
    }
    return true;
  } catch (e) {
    if (context.mounted) showTgSnack(context, apiErrorMessage(e));
    return false;
  }
}

/// Prompts for a shared Box code or URL and opens that shared Box.
Future<void> showOpenSharedBoxDialog(BuildContext context) async {
  final raw = await promptTgText(
    context,
    title: 'Open shared box',
    hint: 'Paste share link or code (e.g. abcd1234)',
  );
  if (raw == null || raw.trim().isEmpty || !context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => BoxDetailScreen(shareCode: raw.trim())),
  );
}

/// Shows Share link (Copy & native Share), Open, Add deck, Edit, Save copy, and Delete options for a Box.
Future<void> showBoxOptionsSheet(
  BuildContext context,
  DeckBoxModel box, {
  VoidCallback? onOpen,
  VoidCallback? onAddDeck,
  VoidCallback? onEdit,
  VoidCallback? onClone,
  VoidCallback? onDelete,
}) async {
  final c = context.tg;
  final shareText = 'Check out my RevisionDeck Box "${box.name}"'
      '${box.subject.isNotEmpty ? ' (${box.subject})' : ''} — ${box.deckCount} decks, ${box.totalCards} cards!\n'
      'Link: ${box.shareLink}\nShare code: ${box.shareCode}';

  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TgSheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(box.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: tgStyle(18, w: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (box.subject.isNotEmpty) box.subject,
                          if (box.exam.isNotEmpty) box.exam,
                          '${box.deckCount} ${box.deckCount == 1 ? 'deck' : 'decks'}',
                          '${box.totalCards} cards',
                        ].join(' · '),
                        style: tgStyle(13, color: c.sub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (box.shareLink.isNotEmpty || box.shareCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                          box.isPublic ? 'Shareable link (Community + Link)' : 'Private share link',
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
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: box.shareLink.isNotEmpty ? box.shareLink : box.shareCode));
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) showTgSnack(context, 'Box link copied');
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.ios_share, size: 19),
                    tooltip: 'Share box',
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await shareInviteText(context, shareText, subject: 'RevisionDeck Box: ${box.name}');
                    },
                  ),
                ],
              ),
            ),
          if (onOpen != null)
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: Text('Open box', style: tgStyle(15.5)),
              onTap: () {
                Navigator.pop(ctx);
                onOpen();
              },
            ),
          if (box.isOwner && onAddDeck != null)
            ListTile(
              leading: const Icon(Icons.add_box_outlined),
              title: Text('Add deck to box', style: tgStyle(15.5)),
              onTap: () {
                Navigator.pop(ctx);
                onAddDeck();
              },
            ),
          if (!box.isOwner && onClone != null)
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: Text('Save copy to My decks', style: tgStyle(15.5)),
              onTap: () {
                Navigator.pop(ctx);
                onClone();
              },
            ),
          if (box.isOwner && onEdit != null)
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text('Edit box details', style: tgStyle(15.5)),
              onTap: () {
                Navigator.pop(ctx);
                onEdit();
              },
            ),
          if (box.isOwner && onDelete != null)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: kDanger),
              title: Text('Delete box', style: tgStyle(15.5, color: kDanger)),
              onTap: () {
                Navigator.pop(ctx);
                onDelete();
              },
            ),
          const SizedBox(height: 6),
        ],
      ),
    ),
  );
}

class _BoxFormSheet extends StatefulWidget {
  final DeckBoxModel? existing;
  final List<DeckModel> availableDecks;

  const _BoxFormSheet({this.existing, this.availableDecks = const []});

  @override
  State<_BoxFormSheet> createState() => _BoxFormSheetState();
}

class _BoxFormSheetState extends State<_BoxFormSheet> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _subject = TextEditingController(text: widget.existing?.subject ?? '');
  late final _desc = TextEditingController(text: widget.existing?.description ?? '');
  late String _exam = (widget.existing?.exam ?? '').isNotEmpty ? widget.existing!.exam : 'GATE';
  late bool _isPublic = widget.existing?.isPublic ?? true;
  final Set<int> _selectedDeckIds = {};
  bool _saving = false;
  String? _nameError;

  static const _quickSubjects = ['Polity', 'Algorithms', 'Biology', 'Physics', 'Economy', 'DBMS'];

  bool get _isEdit => widget.existing != null;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Enter a box name');
      return;
    }
    setState(() {
      _saving = true;
      _nameError = null;
    });
    try {
      final api = context.read<ApiService>();
      final payload = {
        if (_isEdit) 'box_id': widget.existing!.id,
        'name': _name.text.trim(),
        'subject': _subject.text.trim(),
        'exam': _exam,
        'description': _desc.text.trim(),
        'is_public': _isPublic ? 1 : 0,
        if (!_isEdit && _selectedDeckIds.isNotEmpty) 'deck_ids': _selectedDeckIds.toList(),
      };
      final res = await api.post(_isEdit ? '/boxes/update' : '/boxes/create', payload);
      final box = DeckBoxModel.fromJson(res.data['data'] as Map<String, dynamic>);
      ApiService.decksChanged.value++;
      if (!mounted) return;
      Navigator.pop(context, box);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: TgSheetHandle()),
            const SizedBox(height: 6),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: kPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.folder_special_outlined, color: kPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_isEdit ? 'Edit box' : 'New subject box', style: tgStyle(19, w: FontWeight.w600)),
                      Text('Group multiple decks & share with one link',
                          style: tgStyle(13, color: c.sub)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              autofocus: !_isEdit,
              textCapitalization: TextCapitalization.words,
              style: tgStyle(16),
              decoration: InputDecoration(
                labelText: 'Box name',
                hintText: 'e.g. Indian Polity Master Box',
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _subject,
              textCapitalization: TextCapitalization.words,
              style: tgStyle(16),
              decoration: const InputDecoration(
                labelText: 'Subject',
                hintText: 'e.g. Polity, Algorithms, Biology',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in _quickSubjects)
                  ActionChip(
                    label: Text(s, style: tgStyle(12.5)),
                    backgroundColor: c.bg,
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _subject.text = s),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _desc,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              style: tgStyle(15),
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'Notes on what is inside this box',
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: Text('Target exam', style: tgStyle(15)),
              trailing: Text(_exam, style: tgStyle(14.5, w: FontWeight.w500, color: kPrimary)),
              onTap: () async {
                final v = await pickExam(context, _exam);
                if (v != null) setState(() => _exam = v);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isPublic,
              onChanged: (v) => setState(() => _isPublic = v),
              title: Text('Shareable in Community', style: tgStyle(15)),
              subtitle: Text(
                'Anyone with the share link can open it; Community also lets peers discover it.',
                style: tgStyle(12.5, color: c.sub),
              ),
            ),
            if (!_isEdit && widget.availableDecks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Put decks inside this box (${_selectedDeckIds.length} selected)',
                  style: tgStyle(13.5, w: FontWeight.w600, color: kPrimary)),
              const SizedBox(height: 6),
              Container(
                constraints: const BoxConstraints(maxHeight: 170),
                decoration: BoxDecoration(
                  color: c.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.divider),
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final d in widget.availableDecks)
                      CheckboxListTile(
                        dense: true,
                        value: _selectedDeckIds.contains(d.id),
                        onChanged: (checked) => setState(() {
                          if (checked == true) {
                            _selectedDeckIds.add(d.id);
                          } else {
                            _selectedDeckIds.remove(d.id);
                          }
                        }),
                        title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(14.5)),
                        subtitle: Text(
                          '${d.cardCount}/$kMaxCardsPerDeck cards${d.subject.isNotEmpty ? ' · ${d.subject}' : ''}',
                          style: tgStyle(12, color: c.sub),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check),
                label: Text(_isEdit ? 'Save box' : 'Create box'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _subject.dispose();
    _desc.dispose();
    super.dispose();
  }
}
