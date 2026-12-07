import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';

class CreateDeckScreen extends StatefulWidget {
  const CreateDeckScreen({super.key});

  @override
  State<CreateDeckScreen> createState() => _CreateDeckScreenState();
}

class _CreateDeckScreenState extends State<CreateDeckScreen> {
  final _title = TextEditingController();
  final _subject = TextEditingController();
  String _exam = 'GATE';
  bool _isPublic = false;
  bool _saving = false;
  String? _titleError;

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
                icon: Icons.public,
                title: 'Public deck',
                showDivider: false,
                onTap: () => setState(() => _isPublic = !_isPublic),
                trailing: Switch(value: _isPublic, onChanged: (v) => setState(() => _isPublic = v)),
              ),
            ],
          ),
          const TgFootnote('Public decks appear in Community, so other students can practise with them.'),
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
