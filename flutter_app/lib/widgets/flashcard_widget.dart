import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/deck_model.dart';
import '../app_theme.dart';

/// A flip card. Give it a new `key` per card so each one starts on the question side.
class FlashcardWidget extends StatefulWidget {
  final CardModel card;
  final String? label;

  const FlashcardWidget({super.key, required this.card, this.label});

  @override
  State<FlashcardWidget> createState() => _FlashcardWidgetState();
}

class _FlashcardWidgetState extends State<FlashcardWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _animation = CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic);

  void _flip() {
    HapticFeedback.selectionClick();
    _controller.value < 0.5 ? _controller.forward() : _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _flip,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (_, __) {
          final angle = _animation.value * math.pi;
          final front = angle < math.pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle),
            child: front
                ? _Face(card: widget.card, label: widget.label, front: true)
                : Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: _Face(card: widget.card, label: widget.label, front: false),
                  ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

class _Face extends StatelessWidget {
  final CardModel card;
  final String? label;
  final bool front;

  const _Face({required this.card, required this.label, required this.front});

  double _size(String t) => t.length < 70 ? 23 : (t.length < 160 ? 20 : 17);

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final accent = front ? kPrimary : kSuccess;
    final text = front ? card.question : card.answer;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        border: c.isDark ? Border.all(color: c.divider, width: 0.8) : null,
        boxShadow: c.isDark
            ? null
            : [
                BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 10)),
                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 2, offset: const Offset(0, 1)),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          children: [
            Container(height: 5, color: accent),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(front ? Icons.help_outline : Icons.lightbulb_outline, size: 14, color: accent),
                        const SizedBox(width: 4),
                        Text(front ? 'Question' : 'Answer',
                            style: tgStyle(12.5, w: FontWeight.w500, color: accent)),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (label != null) Text(label!, style: tgStyle(13, w: FontWeight.w500, color: c.hint)),
                ],
              ),
            ),
            if (!front)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Text(
                  card.question,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: tgStyle(14, color: c.sub, height: 1.35),
                ),
              ),
            if (!front) const Padding(padding: EdgeInsets.fromLTRB(60, 12, 60, 0), child: Divider()),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: tgStyle(
                      _size(text),
                      w: front ? FontWeight.w500 : FontWeight.w400,
                      color: c.text,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(20)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(front ? Icons.touch_app_outlined : Icons.flip, size: 15, color: c.sub),
                    const SizedBox(width: 6),
                    Text(front ? 'Tap to reveal answer' : 'Tap to flip back', style: tgStyle(13, color: c.sub)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
