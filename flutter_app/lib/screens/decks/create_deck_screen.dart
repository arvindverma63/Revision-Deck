import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/deck_model.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import 'box_sheets.dart';

class CreateDeckScreen extends StatefulWidget {
  final int? initialBoxId;
  final String? initialSubject;
  final String? initialExam;

  const CreateDeckScreen({
    super.key,
    this.initialBoxId,
    this.initialSubject,
    this.initialExam,
  });

  @override
  State<CreateDeckScreen> createState() => _CreateDeckScreenState();
}

class _CreateDeckScreenState extends State<CreateDeckScreen> {
  final _title = TextEditingController();
  late final _subject = TextEditingController(text: widget.initialSubject ?? '');
  late String _exam = (widget.initialExam ?? '').isNotEmpty ? widget.initialExam! : 'GATE';
  late int? _boxId = widget.initialBoxId;
  String? _boxName;
  List<DeckBoxModel> _boxes = [];
  bool _isPublic = false;
  bool _saving = false;
  String? _titleError;

  @override
  void initState() {
    super.initState();
    _loadBoxes();
  }

  Future<void> _loadBoxes() async {
    try {
      final res = await context.read<ApiService>().get('/boxes/list', params: {'filter': 'mine'});
      if (!mounted) return;
      final list = (res.data['data'] as List).map((j) => DeckBoxModel.fromJson(j)).toList();
      setState(() {
        _boxes = list;
        if (_boxId != null) {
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

  Future<void> _pickBox() async {
    final picked = await showModalBottomSheet<int?>(
      context: context,
      useRootNavigator: true,
      backgroundColor: context.tg.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TgSheetHandle(),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined, color: kPrimary),
              title: Text('Create new box', style: tgStyle(15.5, w: FontWeight.w500, color: kPrimary)),
              onTap: () => Navigator.pop(ctx, -1),
            ),
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('No box (unfiled)'),
              trailing: _boxId == null ? const Icon(Icons.check, color: kPrimary) : null,
              onTap: () => Navigator.pop(ctx, 0),
            ),
            for (final b in _boxes)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(b.name),
                subtitle: b.subject.isNotEmpty ? Text(b.subject) : null,
                trailing: _boxId == b.id ? const Icon(Icons.check, color: kPrimary) : null,
                onTap: () => Navigator.pop(ctx, b.id),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == -1) {
      final created = await showCreateOrEditBoxSheet(context);
      if (created != null && mounted) {
        setState(() {
          _boxes = [created, ..._boxes];
          _boxId = created.id;
          _boxName = created.name;
        });
      }
      return;
    }
    setState(() {
      _boxId = picked == 0 ? null : picked;
      _boxName = picked == 0 ? null : _boxes.firstWhere((b) => b.id == picked).name;
    });
  }

  Future<void> _create() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _titleError = 'Enter a deck title');
      return;
    }
    setState(() {
      _saving = true;
      _titleError = null;
    });
    try {
      await context.read<ApiService>().post('/decks/create', {
        'title': _title.text.trim(),
        'exam': _exam,
        'subject': _subject.text.trim(),
        'is_public': _isPublic ? 1 : 0,
        if (_boxId != null) 'box_id': _boxId,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: const Text('New deck')),
      body: ListView(
        children: [
          Container(
            color: c.surface,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _title,
                    builder: (_, v, __) => TgAvatar(
                      name: v.text.isEmpty ? 'Deck' : v.text,
                      size: 56,
                      square: true,
                      colors: examColors(_exam),
                      label: _exam == 'Other' ? null : _exam,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    children: [
                      TextField(
                        controller: _title,
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                        style: tgStyle(16),
                        decoration: InputDecoration(labelText: 'Deck title', errorText: _titleError),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _subject,
                        textCapitalization: TextCapitalization.sentences,
                        style: tgStyle(16),
                        decoration: const InputDecoration(labelText: 'Subject (optional)'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TgSection(
            children: [
              TgSettingsRow(
                icon: Icons.school_outlined,
                title: 'Target exam',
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
          const TgFootnote(
            'Add up to $kMaxCardsPerDeck cards per deck — start with a few now and add more anytime via Edit deck.',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-create-deck',
        onPressed: _saving ? null : _create,
        tooltip: 'Create deck',
        child: _saving
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
            : const Icon(Icons.check),
      ),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    super.dispose();
  }
}
