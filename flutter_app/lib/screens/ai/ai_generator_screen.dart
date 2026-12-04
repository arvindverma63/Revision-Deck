import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import 'doubt_solver_screen.dart';

class AiGeneratorScreen extends StatefulWidget {
  const AiGeneratorScreen({super.key});

  @override
  State<AiGeneratorScreen> createState() => _AiGeneratorScreenState();
}

class _AiGeneratorScreenState extends State<AiGeneratorScreen> {
  final _textController = TextEditingController();
  String _selectedExam = 'GATE';
  final List<String> _exams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

  List<CardModel> _generated = [];
  bool _loading = false;

  Future<void> _generate() async {
    if (_textController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paste some study notes first')),
      );
      return;
    }
    setState(() {
      _loading = true;
      _generated = [];
    });
    try {
      final res = await context.read<ApiService>().post('/ai/generate-flashcards', {
        'text': _textController.text.trim(),
        'exam': _selectedExam,
      });
      setState(() {
        _generated = (res.data['data'] as List)
            .asMap()
            .entries
            .map((e) => CardModel(
                  id: e.key,
                  deckId: 0,
                  question: e.value['question'] as String,
                  answer: e.value['answer'] as String,
                ))
            .toList();
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('AI generation failed. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Tools'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DoubtSolverScreen()),
            ),
            icon: const Icon(Icons.help_outline),
            label: const Text('Ask Doubt'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('AI Flashcard Generator',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('Paste your notes → AI creates 15 flashcards instantly',
                style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedExam,
              decoration: const InputDecoration(
                  labelText: 'Exam', border: OutlineInputBorder()),
              items: _exams
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedExam = v!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _textController,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Paste your study notes here',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _loading ? null : _generate,
                icon: _loading
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.auto_awesome),
                label: Text(_loading ? 'Generating…' : 'Generate Flashcards'),
              ),
            ),
            if (_generated.isNotEmpty) ...[
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_generated.length} Cards Generated',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  TextButton(
                    onPressed: _saveToDeck,
                    child: const Text('Save to Deck'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ..._generated.map((card) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Q: ${card.question}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('A: ${card.answer}',
                              style: const TextStyle(color: Colors.grey)),
                        ],
                      ),
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _saveToDeck() async {
    final nameController = TextEditingController(text: 'AI Generated Deck');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save to New Deck'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
              labelText: 'Deck Name', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );

    if (confirmed != true) return;

    final api = context.read<ApiService>();
    final res = await api.post('/decks/create', {
      'title': nameController.text.trim(),
      'exam': _selectedExam,
      'subject': 'AI Generated',
    });
    final deckId = res.data['data']['deck_id'];

    for (final card in _generated) {
      await api.post('/cards/create', {
        'deck_id': deckId,
        'question': card.question,
        'answer': card.answer,
      });
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Deck saved!')),
      );
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }
}
