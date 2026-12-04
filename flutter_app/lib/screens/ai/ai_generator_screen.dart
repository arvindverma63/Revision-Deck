import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../app_theme.dart';
import 'doubt_solver_screen.dart';

class AiGeneratorScreen extends StatefulWidget {
  const AiGeneratorScreen({super.key});

  @override
  State<AiGeneratorScreen> createState() => _AiGeneratorScreenState();
}

class _AiGeneratorScreenState extends State<AiGeneratorScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  final _textController = TextEditingController();
  String _selectedExam = 'GATE';
  final List<String> _exams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

  List<CardModel> _generated = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
  }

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
        _generated = (res.data['data'] as List).asMap().entries.map((e) => CardModel(
              id: e.key,
              deckId: 0,
              question: e.value['question'] as String,
              answer: e.value['answer'] as String,
            )).toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('AI generation failed. Try again.')),
        );
      }
    }
  }

  Future<void> _saveToDeck() async {
    final nameController = TextEditingController(text: 'AI Generated Deck');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Save to new deck',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(hintText: 'Deck name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                  minimumSize: const Size(80, 36)),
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
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Deck saved!')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('AI Tools'),
        bottom: TabBar(
          controller: _tab,
          tabs: const [
            Tab(text: 'Flashcard Generator'),
            Tab(text: 'Ask a Doubt'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _GeneratorTab(
            textController: _textController,
            selectedExam: _selectedExam,
            exams: _exams,
            loading: _loading,
            generated: _generated,
            onExamChanged: (v) => setState(() => _selectedExam = v!),
            onGenerate: _generate,
            onSave: _saveToDeck,
          ),
          const DoubtSolverScreen(),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tab.dispose();
    _textController.dispose();
    super.dispose();
  }
}

class _GeneratorTab extends StatelessWidget {
  final TextEditingController textController;
  final String selectedExam;
  final List<String> exams;
  final bool loading;
  final List<CardModel> generated;
  final ValueChanged<String?> onExamChanged;
  final VoidCallback onGenerate;
  final VoidCallback onSave;

  const _GeneratorTab({
    required this.textController,
    required this.selectedExam,
    required this.exams,
    required this.loading,
    required this.generated,
    required this.onExamChanged,
    required this.onGenerate,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header card ────────────────────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF667EEA), Color(0xFF764BA2)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.auto_awesome, color: Colors.white, size: 28),
                const SizedBox(height: 10),
                Text('AI Flashcard Generator',
                    style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
                const SizedBox(height: 4),
                Text('Paste your notes → get 15 flashcards instantly',
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Colors.white.withOpacity(0.8))),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Exam picker ────────────────────────────────────────────────
          DropdownButtonFormField<String>(
            value: selectedExam,
            style: GoogleFonts.inter(fontSize: 14, color: kText),
            decoration: const InputDecoration(
              hintText: 'Target exam',
              prefixIcon: Icon(Icons.school_outlined, size: 18, color: kSub),
            ),
            items: exams
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: onExamChanged,
          ),
          const SizedBox(height: 12),

          // ── Notes input ────────────────────────────────────────────────
          TextField(
            controller: textController,
            maxLines: 8,
            style: GoogleFonts.inter(fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'Paste your study notes, chapter summary, or topic here…',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),

          // ── Generate button ────────────────────────────────────────────
          SizedBox(
            width: double.infinity, height: 50,
            child: FilledButton.icon(
              onPressed: loading ? null : onGenerate,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF667EEA),
              ),
              icon: loading
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.auto_awesome, size: 18),
              label: Text(loading ? 'Generating…' : 'Generate Flashcards'),
            ),
          ),

          // ── Results ────────────────────────────────────────────────────
          if (generated.isNotEmpty) ...[
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${generated.length} cards generated',
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: kText)),
                TextButton.icon(
                  onPressed: onSave,
                  icon: const Icon(Icons.save_outlined, size: 16),
                  label: const Text('Save to Deck'),
                  style: TextButton.styleFrom(
                      foregroundColor: kPrimary,
                      textStyle: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...generated.asMap().entries.map((e) => _AiCard(
                  index: e.key + 1,
                  card: e.value,
                )),
          ],
        ],
      ),
    );
  }
}

class _AiCard extends StatefulWidget {
  final int index;
  final CardModel card;
  const _AiCard({required this.index, required this.card});

  @override
  State<_AiCard> createState() => _AiCardState();
}

class _AiCardState extends State<_AiCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _expanded = !_expanded),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kDivider),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 24, height: 24,
                    decoration: BoxDecoration(
                      color: kPrimary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: Text('${widget.index}',
                        style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: kPrimary)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(widget.card.question,
                        style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: kText)),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: kSub,
                  ),
                ],
              ),
              if (_expanded) ...[
                const SizedBox(height: 10),
                Container(height: 1, color: kDivider),
                const SizedBox(height: 10),
                Text(widget.card.answer,
                    style: GoogleFonts.inter(
                        fontSize: 13, color: kSub, height: 1.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
