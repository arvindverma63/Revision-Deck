import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';

class VibeCheckScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const VibeCheckScreen({super.key, required this.onComplete});

  @override
  State<VibeCheckScreen> createState() => _VibeCheckScreenState();
}

class _VibeCheckScreenState extends State<VibeCheckScreen> {
  String _studyStyle = 'silent';
  String _studyTime  = 'morning';
  String _level      = 'beginner';
  bool   _loading    = false;

  Future<void> _save() async {
    setState(() => _loading = true);
    try {
      await context.read<ApiService>().post('/users/update', {
        'study_style': _studyStyle,
        'study_time': _studyTime,
        'level': _level,
      });
    } catch (_) {}
    setState(() => _loading = false);
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 48),
            Row(mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(3, (i) {
                  final active = i == 2;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 20 : 6, height: 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: active ? kPrimary : kDivider,
                    ),
                  );
                })),
            const SizedBox(height: 32),
            Container(
              width: 60, height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFF093FB), Color(0xFFF5576C)],
                  begin: Alignment.topLeft, end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 32),
            ),
            const SizedBox(height: 20),
            Text('Study Vibe\nCheck',
                style: GoogleFonts.inter(
                    fontSize: 26, fontWeight: FontWeight.w800, color: kText, height: 1.2)),
            const SizedBox(height: 8),
            Text('Help us find your perfect study partners',
                style: GoogleFonts.inter(fontSize: 14, color: kSub)),
            const SizedBox(height: 28),

            _SectionLabel('How do you prefer to study?'),
            const SizedBox(height: 10),
            _ChipGroup(
              options: const {
                'silent': '🤫  Silent study',
                'discussion': '💬  Group discussion',
              },
              selected: _studyStyle,
              onSelect: (v) => setState(() => _studyStyle = v),
            ),
            const SizedBox(height: 20),

            _SectionLabel('Best study time for you?'),
            const SizedBox(height: 10),
            _ChipGroup(
              options: const {
                'morning':   '🌅  Morning  6am–12pm',
                'afternoon': '☀️  Afternoon  12pm–6pm',
                'night':     '🌙  Night  6pm–12am',
              },
              selected: _studyTime,
              onSelect: (v) => setState(() => _studyTime = v),
            ),
            const SizedBox(height: 20),

            _SectionLabel('What\'s your current level?'),
            const SizedBox(height: 10),
            _ChipGroup(
              options: const {
                'beginner':     '🌱  Beginner — just starting',
                'intermediate': '📚  Intermediate — solid base',
                'serious':      '🔥  Serious — full-time prep',
              },
              selected: _level,
              onSelect: (v) => setState(() => _level = v),
            ),

            const SizedBox(height: 36),
            SizedBox(
              width: double.infinity, height: 50,
              child: FilledButton(
                onPressed: _loading ? null : _save,
                child: _loading
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text("Let's go!"),
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: kText));
}

class _ChipGroup extends StatelessWidget {
  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onSelect;

  const _ChipGroup({
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8, runSpacing: 8,
      children: options.entries.map((e) {
        final isSelected = e.key == selected;
        return GestureDetector(
          onTap: () => onSelect(e.key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected ? kPrimary.withOpacity(0.1) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected ? kPrimary : kDivider,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Text(e.value,
                style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected ? kPrimary : kText)),
          ),
        );
      }).toList(),
    );
  }
}
