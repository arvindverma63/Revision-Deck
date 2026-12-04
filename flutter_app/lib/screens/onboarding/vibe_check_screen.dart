import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';

class VibeCheckScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const VibeCheckScreen({super.key, required this.onComplete});

  @override
  State<VibeCheckScreen> createState() => _VibeCheckScreenState();
}

class _VibeCheckScreenState extends State<VibeCheckScreen> {
  String _studyStyle = 'silent';
  String _studyTime = 'morning';
  String _level = 'beginner';
  bool _loading = false;

  Future<void> _save() async {
    setState(() => _loading = true);
    try {
      await context.read<ApiService>().post('/users/update', {
        'study_style': _studyStyle,
        'study_time': _studyTime,
        'level': _level,
      });
    } catch (_) {
      // Non-critical — continue regardless
    }
    setState(() => _loading = false);
    widget.onComplete();
  }

  Widget _choice(String label, String value, String groupValue, ValueChanged<String?> onChanged) {
    return RadioListTile<String>(
      title: Text(label),
      value: value,
      groupValue: groupValue,
      onChanged: onChanged,
      dense: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text('Study Vibe Check',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('Help us find your perfect study partners'),
            const SizedBox(height: 24),
            _section('Study Style'),
            _choice('Silent study', 'silent', _studyStyle,
                (v) => setState(() => _studyStyle = v!)),
            _choice('Group discussion', 'discussion', _studyStyle,
                (v) => setState(() => _studyStyle = v!)),
            const SizedBox(height: 16),
            _section('Preferred Time'),
            _choice('Morning (6am–12pm)', 'morning', _studyTime,
                (v) => setState(() => _studyTime = v!)),
            _choice('Afternoon (12pm–6pm)', 'afternoon', _studyTime,
                (v) => setState(() => _studyTime = v!)),
            _choice('Night (6pm–12am)', 'night', _studyTime,
                (v) => setState(() => _studyTime = v!)),
            const SizedBox(height: 16),
            _section('Your Level'),
            _choice('Beginner — just starting out', 'beginner', _level,
                (v) => setState(() => _level = v!)),
            _choice('Intermediate — solid foundation', 'intermediate', _level,
                (v) => setState(() => _level = v!)),
            _choice('Serious — full-time prep', 'serious', _level,
                (v) => setState(() => _level = v!)),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _loading ? null : _save,
                child: _loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Text("Let's go!"),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      );
}
