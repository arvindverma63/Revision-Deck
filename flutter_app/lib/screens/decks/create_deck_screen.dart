import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';

class CreateDeckScreen extends StatefulWidget {
  const CreateDeckScreen({super.key});

  @override
  State<CreateDeckScreen> createState() => _CreateDeckScreenState();
}

class _CreateDeckScreenState extends State<CreateDeckScreen> {
  final _titleController   = TextEditingController();
  final _subjectController = TextEditingController();
  String _selectedExam = 'GATE';
  bool _isPublic = false;
  bool _loading  = false;

  final List<String> _exams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

  Future<void> _create() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please enter a title')));
      return;
    }
    setState(() => _loading = true);
    try {
      await context.read<ApiService>().post('/decks/create', {
        'title':     _titleController.text.trim(),
        'exam':      _selectedExam,
        'subject':   _subjectController.text.trim(),
        'is_public': _isPublic ? 1 : 0,
      });
      if (mounted) Navigator.pop(context);
    } catch (_) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Failed to create deck')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('New Deck')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              style: GoogleFonts.inter(fontSize: 15),
              decoration: const InputDecoration(
                hintText: 'Deck title',
                prefixIcon: Icon(Icons.layers_outlined, size: 18, color: kSub),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _selectedExam,
              style: GoogleFonts.inter(fontSize: 15, color: kText),
              decoration: const InputDecoration(
                hintText: 'Target exam',
                prefixIcon: Icon(Icons.school_outlined, size: 18, color: kSub),
              ),
              items: _exams
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedExam = v!),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _subjectController,
              textCapitalization: TextCapitalization.sentences,
              style: GoogleFonts.inter(fontSize: 15),
              decoration: const InputDecoration(
                hintText: 'Subject (optional)',
                prefixIcon: Icon(Icons.book_outlined, size: 18, color: kSub),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kDivider),
              ),
              child: SwitchListTile(
                title: Text('Make Public',
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w500, color: kText)),
                subtitle: Text('Other students can find and use this deck',
                    style: GoogleFonts.inter(fontSize: 12, color: kSub)),
                value: _isPublic,
                activeColor: kPrimary,
                onChanged: (v) => setState(() => _isPublic = v),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _loading ? null : _create,
                child: _loading
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Text('Create Deck'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    super.dispose();
  }
}
