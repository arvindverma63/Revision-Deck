import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/deck_model.dart';
import '../app_theme.dart';

class FlashcardWidget extends StatefulWidget {
  final CardModel card;

  const FlashcardWidget({super.key, required this.card});

  @override
  State<FlashcardWidget> createState() => _FlashcardWidgetState();
}

class _FlashcardWidgetState extends State<FlashcardWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final Animation<double> _animation =
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut);

  @override
  void didUpdateWidget(FlashcardWidget old) {
    super.didUpdateWidget(old);
    if (old.card.id != widget.card.id) _controller.value = 0;
  }

  void _flip() => _controller.isDismissed || _controller.status == AnimationStatus.reverse
      ? _controller.forward()
      : _controller.reverse();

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
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            child: front
                ? _Face(text: widget.card.question, label: 'Question', accent: kPrimary, front: true)
                : Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: _Face(text: widget.card.answer, label: 'Answer', accent: kSuccess, front: false),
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
  final String text;
  final String label;
  final Color accent;
  final bool front;

  const _Face({required this.text, required this.label, required this.accent, required this.front});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: front ? kSurface : const Color(0xFFF4FBF2),
        borderRadius: BorderRadius.circular(16),
        border: Border(top: BorderSide(color: accent, width: 4)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.07), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        children: [
          Text(label.toUpperCase(),
              style: tgStyle(12, w: FontWeight.w500, color: accent, letterSpacing: 1.2)),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: tgStyle(front ? 20 : 18, w: front ? FontWeight.w500 : FontWeight.w400, height: 1.45),
                ),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.touch_app_outlined, size: 15, color: kHint),
              const SizedBox(width: 4),
              Text(front ? 'Tap to show answer' : 'Tap to see question', style: tgStyle(13, color: kHint)),
            ],
          ),
        ],
      ),
    );
  }
}
