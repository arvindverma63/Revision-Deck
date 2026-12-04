import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';

class DoubtSolverScreen extends StatefulWidget {
  const DoubtSolverScreen({super.key});

  @override
  State<DoubtSolverScreen> createState() => _DoubtSolverScreenState();
}

class _DoubtSolverScreenState extends State<DoubtSolverScreen> {
  final _questionController = TextEditingController();
  String _selectedExam = 'GATE';
  String? _answer;
  bool _loading = false;

  final List<String> _exams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

  Future<void> _ask() async {
    if (_questionController.text.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _answer = null;
    });
    try {
      final res = await context.read<ApiService>().post('/ai/solve-doubt', {
        'question': _questionController.text.trim(),
        'exam': _selectedExam,
      });
      setState(() {
        _answer = res.data['data']['answer'] as String;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to get answer. Check connection.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4FACFE), Color(0xFF00F2FE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.help_outline_rounded,
                    color: Colors.white, size: 28),
                const SizedBox(height: 10),
                Text('AI Doubt Solver',
                    style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
                const SizedBox(height: 4),
                Text('Ask anything from your syllabus',
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Colors.white.withOpacity(0.8))),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _selectedExam,
            style: GoogleFonts.inter(fontSize: 14, color: kText),
            decoration: const InputDecoration(
              hintText: 'Target exam',
              prefixIcon: Icon(Icons.school_outlined, size: 18, color: kSub),
            ),
            items: _exams
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) => setState(() => _selectedExam = v!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _questionController,
            maxLines: 5,
            style: GoogleFonts.inter(fontSize: 14),
            decoration: const InputDecoration(
              hintText: 'What is the difference between JVM and JRE?',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: _loading ? null : _ask,
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF4FACFE)),
              icon: _loading
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(_loading ? 'Thinking…' : 'Ask AI'),
            ),
          ),
          if (_answer != null) ...[
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kDivider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.auto_awesome,
                        size: 16, color: Color(0xFF4FACFE)),
                    const SizedBox(width: 6),
                    Text('AI Answer',
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: Color(0xFF4FACFE))),
                  ]),
                  const SizedBox(height: 10),
                  Text(_answer!,
                      style: GoogleFonts.inter(
                          fontSize: 14, color: kText, height: 1.6)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }
}
