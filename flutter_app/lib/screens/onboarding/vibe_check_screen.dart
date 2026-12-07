import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';

class VibeCheckScreen extends StatefulWidget {
  final VoidCallback onComplete;
  final String buttonLabel;
  final bool showIntro;
  final String? initialStyle;
  final String? initialTime;
  final String? initialLevel;

  const VibeCheckScreen({
    super.key,
    required this.onComplete,
    this.buttonLabel = 'Continue',
    this.showIntro = true,
    this.initialStyle,
    this.initialTime,
    this.initialLevel,
  });

  @override
  State<VibeCheckScreen> createState() => _VibeCheckScreenState();
}

class _VibeCheckScreenState extends State<VibeCheckScreen> {
  late String _style = widget.initialStyle ?? 'silent';
  late String _time = widget.initialTime ?? 'morning';
  late String _level = widget.initialLevel ?? 'beginner';
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().post('/users/update', {
        'study_style': _style,
        'study_time': _time,
        'level': _level,
      });
      if (!mounted) return;
      widget.onComplete();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return ColoredBox(
      color: c.bg,
      child: SafeArea(
        top: widget.showIntro,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  if (widget.showIntro)
                    Container(
                      color: c.surface,
                      padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                      child: Column(
                        children: [
                          const TgAvatar(
                            name: 'Vibe',
                            size: 72,
                            icon: Icons.bolt_rounded,
                            colors: [Color(0xFFFFCD6A), Color(0xFFFFA85C)],
                          ),
                          const SizedBox(height: 14),
                          Text('Your study style', style: tgStyle(22, w: FontWeight.w500)),
                          const SizedBox(height: 6),
                          Text('This helps us match you with the right study partners.',
                              textAlign: TextAlign.center, style: tgStyle(15, color: c.sub)),
                        ],
                      ),
                    ),
                  _OptionSection(
                    header: 'How do you like to study?',
                    selected: _style,
                    onSelect: (v) => setState(() => _style = v),
                    options: const [
                      ('silent', 'Silent study', 'Quiet, focused sessions'),
                      ('discussion', 'Group discussion', 'Learn by talking it through'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _OptionSection(
                    header: 'When do you study best?',
                    selected: _time,
                    onSelect: (v) => setState(() => _time = v),
                    options: const [
                      ('morning', 'Morning', '6 am – 12 pm'),
                      ('afternoon', 'Afternoon', '12 pm – 6 pm'),
                      ('night', 'Night', '6 pm – 12 am'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _OptionSection(
                    header: 'Your current level',
                    selected: _level,
                    onSelect: (v) => setState(() => _level = v),
                    options: const [
                      ('beginner', 'Beginner', 'Just getting started'),
                      ('intermediate', 'Intermediate', 'Comfortable with the basics'),
                      ('serious', 'Serious', 'Full-time preparation'),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            Container(
              color: c.surface,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(widget.buttonLabel),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionSection extends StatelessWidget {
  final String header;
  final String selected;
  final ValueChanged<String> onSelect;
  final List<(String, String, String)> options;

  const _OptionSection({
    required this.header,
    required this.selected,
    required this.onSelect,
    required this.options,
  });

  @override
  Widget build(BuildContext context) {
    return TgSection(
      header: header,
      children: [
        for (var i = 0; i < options.length; i++)
          TgSettingsRow(
            title: options[i].$2,
            subtitle: options[i].$3,
            showDivider: i != options.length - 1,
            onTap: () => onSelect(options[i].$1),
            trailing: selected == options[i].$1
                ? const Icon(Icons.check_circle, color: kPrimary, size: 24)
                : Icon(Icons.radio_button_unchecked, color: context.tg.divider, size: 24),
          ),
      ],
    );
  }
}
