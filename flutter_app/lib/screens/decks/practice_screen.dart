import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/deck_model.dart';
import '../../widgets/flashcard_widget.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/animations.dart';
import '../../app_theme.dart';
import 'deck_edit_screen.dart';

class PracticeScreen extends StatefulWidget {
  final DeckModel deck;
  final bool canEdit;
  final String? boxCode;

  const PracticeScreen({super.key, required this.deck, this.canEdit = false, this.boxCode});

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  final _swipeKey = GlobalKey<_SwipeCardState>();
  final _stopwatch = Stopwatch();
  List<CardModel> _all = [];
  List<CardModel> _session = [];
  final List<bool> _results = [];
  int _round = 0;
  bool _reviewingMissed = false;
  bool _loading = true;
  String? _error;

  int get _pos => _results.length;
  bool get _done => _session.isNotEmpty && _pos >= _session.length;
  int get _known => _results.where((r) => r).length;
  int get _learning => _results.where((r) => !r).length;

  @override
  void initState() {
    super.initState();
    _loadCards();
  }

  Future<void> _loadCards() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final params = <String, dynamic>{'deck_id': widget.deck.id};
      if (widget.boxCode != null && widget.boxCode!.isNotEmpty) {
        params['box_code'] = widget.boxCode;
      }
      final res = await context.read<ApiService>().get('/cards/list', params: params);
      if (!mounted) return;
      setState(() {
        _all = (res.data['data'] as List).map((j) => CardModel.fromJson(j)).toList();
        _loading = false;
      });
      _startSession(_all);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _loading = false;
      });
    }
  }

  void _startSession(List<CardModel> cards, {bool shuffle = false, bool missed = false}) {
    final list = List<CardModel>.from(cards);
    if (shuffle) list.shuffle(math.Random());
    setState(() {
      _session = list;
      _results.clear();
      _round++;
      _reviewingMissed = missed;
    });
    _stopwatch
      ..reset()
      ..start();
  }

  void _decide(bool known) {
    HapticFeedback.lightImpact();
    setState(() => _results.add(known));
    if (_done) {
      _stopwatch.stop();
      HapticFeedback.mediumImpact();
      _logSession();
    }
  }

  Future<void> _logSession() async {
    try {
      await context.read<ApiService>().post('/practice/log', {
        'deck_id': widget.deck.id,
        'known': _known,
        'total': _session.length,
        'duration_sec': _stopwatch.elapsed.inSeconds,
        'review_round': _reviewingMissed,
      });
      ApiService.decksChanged.value++;
    } catch (_) {
      // History is best-effort; never interrupt the result screen.
    }
  }

  void _undo() {
    if (_results.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _results.removeLast());
    if (!_stopwatch.isRunning) _stopwatch.start();
  }

  List<CardModel> get _missed => [
        for (var i = 0; i < _results.length; i++)
          if (!_results[i]) _session[i],
      ];

  Future<void> _addCard() async {
    if (_all.length >= kMaxCardsPerDeck) {
      showTgSnack(context, 'This deck already has the maximum $kMaxCardsPerDeck cards.');
      return;
    }
    final added = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => AddCardSheet(deckId: widget.deck.id, currentCount: _all.length),
    );
    if (added == true) {
      ApiService.decksChanged.value++;
      _loadCards();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final inSession = !_loading && _error == null && _session.isNotEmpty && !_done;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.deck.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tgStyle(18, w: FontWeight.w500, color: Colors.white)),
            Text(
              inSession
                  ? '${_reviewingMissed ? 'Reviewing missed · ' : ''}Card ${_pos + 1} of ${_session.length}'
                  : (widget.deck.subject.isNotEmpty ? '${widget.deck.exam} · ${widget.deck.subject}' : widget.deck.exam),
              style: tgStyle(13, color: Colors.white.withValues(alpha: 0.75)),
            ),
          ],
        ),
        actions: [
          if (inSession && _session.length > 1)
            IconButton(
              icon: const Icon(Icons.shuffle),
              tooltip: 'Shuffle and restart',
              onPressed: () {
                _startSession(_session, shuffle: true, missed: _reviewingMissed);
                showTgSnack(context, 'Cards shuffled');
              },
            ),
          if (widget.canEdit && _all.length < kMaxCardsPerDeck)
            IconButton(
              icon: const Icon(Icons.add_card_outlined),
              tooltip: 'Add card (${_all.length}/$kMaxCardsPerDeck)',
              onPressed: _addCard,
            ),
          if (widget.canEdit)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit deck and cards',
              onPressed: () async {
                final changed = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => DeckEditScreen(deck: widget.deck)),
                );
                if (changed == true) _loadCards();
              },
            ),
        ],
        bottom: inSession
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _pos / _session.length),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v,
                    minHeight: 3,
                    backgroundColor: c.headerDark,
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              )
            : null,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return TgEmptyState(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load cards",
        message: _error,
        actionLabel: 'Try again',
        onAction: _loadCards,
      );
    }
    if (_all.isEmpty) {
      return TgEmptyState(
        icon: Icons.style_outlined,
        title: 'No cards yet',
        message: widget.canEdit
            ? 'Add your first flashcard to start practising.'
            : 'This deck has no cards to practise yet.',
        actionLabel: widget.canEdit ? 'Add card' : null,
        onAction: widget.canEdit ? _addCard : null,
      );
    }
    if (_done) {
      final missed = _missed;
      return _Result(
        known: _known,
        total: _session.length,
        elapsed: _stopwatch.elapsed,
        missedCount: missed.length,
        onReviewMissed: missed.isEmpty ? null : () => _startSession(missed, missed: true),
        onRestart: () => _startSession(_all),
      );
    }

    final card = _session[_pos];
    final remaining = _session.length - _pos;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                _Counter(icon: Icons.close, count: _learning, label: 'Learning', color: kDanger),
                const Spacer(),
                Text('$remaining left', style: tgStyle(13, w: FontWeight.w500, color: context.tg.sub)),
                const Spacer(),
                _Counter(icon: Icons.check, count: _known, label: 'Known', color: kSuccess),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  if (remaining > 2) const _StackLayer(depth: 2),
                  if (remaining > 1) const _StackLayer(depth: 1),
                  _SwipeCard(
                    key: _swipeKey,
                    keyOfCard: ValueKey('${card.id}-$_pos-$_round'),
                    onDecision: _decide,
                    child: FadeSlideIn(
                      key: ValueKey('in-${card.id}-$_pos-$_round'),
                      duration: const Duration(milliseconds: 240),
                      offset: const Offset(0, 0.03),
                      child: FlashcardWidget(
                        key: ValueKey('fc-${card.id}-$_pos-$_round'),
                        card: card,
                        label: '${_pos + 1}/${_session.length}',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_pos == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('Swipe right if you know it, left to keep learning',
                  style: tgStyle(13, color: context.tg.hint)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _RoundAction(
                  icon: Icons.close_rounded,
                  label: 'Still learning',
                  color: kDanger,
                  size: 64,
                  onTap: () => _swipeKey.currentState?.swipe(false),
                ),
                _RoundAction(
                  icon: Icons.undo_rounded,
                  label: 'Undo',
                  color: context.tg.sub,
                  size: 48,
                  onTap: _results.isEmpty ? null : _undo,
                ),
                _RoundAction(
                  icon: Icons.check_rounded,
                  label: 'Know it',
                  color: kSuccess,
                  size: 64,
                  onTap: () => _swipeKey.currentState?.swipe(true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Swipeable card ──────────────────────────────────────────────────────────
class _SwipeCard extends StatefulWidget {
  final Widget child;
  final Key keyOfCard;
  final ValueChanged<bool> onDecision;

  const _SwipeCard({super.key, required this.child, required this.keyOfCard, required this.onDecision});

  @override
  State<_SwipeCard> createState() => _SwipeCardState();
}

class _SwipeCardState extends State<_SwipeCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  Offset _drag = Offset.zero;
  Animation<Offset>? _anim;
  bool _flying = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (_anim != null) setState(() => _drag = _anim!.value);
    });
  }

  @override
  void didUpdateWidget(_SwipeCard old) {
    super.didUpdateWidget(old);
    if (old.keyOfCard != widget.keyOfCard) {
      _c.stop();
      _anim = null;
      _flying = false;
      _drag = Offset.zero;
    }
  }

  Future<void> _animateTo(Offset target, Duration d, Curve curve) async {
    _anim = Tween(begin: _drag, end: target).animate(CurvedAnimation(parent: _c, curve: curve));
    _c.duration = d;
    await _c.forward(from: 0);
  }

  Future<void> swipe(bool known) async {
    if (_flying) return;
    _flying = true;
    final width = context.size?.width ?? 360;
    await _animateTo(Offset((known ? 1 : -1) * width * 1.4, _drag.dy + 30), const Duration(milliseconds: 260),
        Curves.easeIn);
    if (mounted) widget.onDecision(known);
  }

  void _onEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond.dx;
    if (_drag.dx.abs() > 110 || v.abs() > 900) {
      swipe(_drag.dx.abs() > 20 ? _drag.dx > 0 : v > 0);
    } else {
      _animateTo(Offset.zero, const Duration(milliseconds: 280), Curves.easeOutBack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final progress = (_drag.dx / 120).clamp(-1.0, 1.0);
    return GestureDetector(
      onPanUpdate: _flying
          ? null
          : (d) => setState(() => _drag += Offset(d.delta.dx, d.delta.dy * 0.25)),
      onPanEnd: _flying ? null : _onEnd,
      child: Transform.translate(
        offset: _drag,
        child: Transform.rotate(
          angle: (_drag.dx / width) * 0.35,
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              IgnorePointer(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 80),
                  opacity: progress.abs(),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      color: (progress >= 0 ? kSuccess : kDanger).withValues(alpha: 0.10),
                      border: Border.all(color: progress >= 0 ? kSuccess : kDanger, width: 2.5),
                    ),
                    alignment: progress >= 0 ? const Alignment(-0.75, -0.8) : const Alignment(0.75, -0.8),
                    child: Transform.rotate(
                      angle: progress >= 0 ? -0.25 : 0.25,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          border: Border.all(color: progress >= 0 ? kSuccess : kDanger, width: 2.5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          progress >= 0 ? 'KNOW IT' : 'LEARNING',
                          style: tgStyle(20,
                              w: FontWeight.w700,
                              color: progress >= 0 ? kSuccess : kDanger,
                              letterSpacing: 1.5),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
}

class _StackLayer extends StatelessWidget {
  final int depth;
  const _StackLayer({required this.depth});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Positioned.fill(
      child: Transform.translate(
        offset: Offset(0, depth * 10.0),
        child: Transform.scale(
          scale: 1 - depth * 0.05,
          alignment: Alignment.bottomCenter,
          child: Container(
            decoration: BoxDecoration(
              color: Color.lerp(c.surface, c.bg, depth * 0.35),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  final IconData icon;
  final int count;
  final String label;
  final Color color;
  const _Counter({required this.icon, required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Text('$count', key: ValueKey(count), style: tgStyle(15, w: FontWeight.w700, color: color)),
          ),
          const SizedBox(width: 4),
          Text(label, style: tgStyle(13, w: FontWeight.w500, color: color)),
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final double size;
  final VoidCallback? onTap;

  const _RoundAction({required this.icon, required this.label, required this.color, required this.size, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final enabled = onTap != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: enabled ? 1 : 0.4,
          child: Material(
            color: c.surface,
            shape: const CircleBorder(),
            elevation: enabled ? 3 : 0,
            shadowColor: Colors.black26,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(icon, color: color, size: size * 0.48),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: tgStyle(12.5, w: FontWeight.w500, color: enabled ? c.sub : c.hint)),
      ],
    );
  }
}

// ─── Result ──────────────────────────────────────────────────────────────────
class _Result extends StatelessWidget {
  final int known;
  final int total;
  final Duration elapsed;
  final int missedCount;
  final VoidCallback? onReviewMissed;
  final VoidCallback onRestart;

  const _Result({
    required this.known,
    required this.total,
    required this.elapsed,
    required this.missedCount,
    required this.onReviewMissed,
    required this.onRestart,
  });

  String get _time {
    final m = elapsed.inMinutes;
    final s = elapsed.inSeconds % 60;
    return m > 0 ? '${m}m ${s}s' : '${s}s';
  }

  @override
  Widget build(BuildContext context) {
    final ratio = total > 0 ? known / total : 0.0;
    final pct = (ratio * 100).round();
    final color = pct >= 70 ? kSuccess : (pct >= 50 ? kWarning : kDanger);
    final headline = pct == 100
        ? 'Perfect round!'
        : pct >= 70
            ? 'Great work!'
            : (pct >= 50 ? 'Good progress' : 'Keep practising');
    final message = missedCount == 0
        ? 'You knew every card in this round.'
        : missedCount == 1
            ? "Review the card you missed while it's fresh."
            : 'Review the $missedCount cards you missed while they are fresh.';

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 20),
        children: [
          Center(
            child: PopIn(
              child: SizedBox(
                width: 148,
                height: 148,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ratio),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: v,
                        strokeWidth: 10,
                        backgroundColor: context.tg.divider,
                        valueColor: AlwaysStoppedAnimation(color),
                        strokeCap: StrokeCap.round,
                      ),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${(v * 100).round()}%', style: tgStyle(34, w: FontWeight.w500, color: color)),
                            Text('known', style: tgStyle(13, color: context.tg.sub)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          FadeSlideIn(
            delay: const Duration(milliseconds: 150),
            child: Column(
              children: [
                Text(headline, textAlign: TextAlign.center, style: tgStyle(22, w: FontWeight.w500)),
                const SizedBox(height: 6),
                Text(message, textAlign: TextAlign.center, style: tgStyle(15, color: context.tg.sub, height: 1.35)),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FadeSlideIn(
            delay: const Duration(milliseconds: 250),
            child: Row(
              children: [
                _StatTile(icon: Icons.check_circle_outline, value: '$known', label: 'Known', color: kSuccess),
                const SizedBox(width: 10),
                _StatTile(icon: Icons.replay_circle_filled_outlined, value: '$missedCount', label: 'Learning',
                    color: kDanger),
                const SizedBox(width: 10),
                _StatTile(icon: Icons.timer_outlined, value: _time, label: 'Time', color: kPrimary),
              ],
            ),
          ),
          const SizedBox(height: 28),
          FadeSlideIn(
            delay: const Duration(milliseconds: 350),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onReviewMissed != null) ...[
                  FilledButton.icon(
                    onPressed: onReviewMissed,
                    icon: const Icon(Icons.replay, size: 20),
                    label: Text('Review $missedCount missed ${missedCount == 1 ? 'card' : 'cards'}'),
                  ),
                  const SizedBox(height: 10),
                ],
                OutlinedButton.icon(
                  onPressed: onRestart,
                  style: OutlinedButton.styleFrom(backgroundColor: context.tg.surface),
                  icon: const Icon(Icons.restart_alt, size: 20),
                  label: Text('Practise all $total again'),
                ),
                const SizedBox(height: 4),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back to decks')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  const _StatTile({required this.icon, required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(value, style: tgStyle(18, w: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(label, style: tgStyle(12.5, color: c.sub)),
          ],
        ),
      ),
    );
  }
}

// ─── Add card ────────────────────────────────────────────────────────────────
class AddCardSheet extends StatefulWidget {
  final int deckId;
  final int? currentCount;
  const AddCardSheet({super.key, required this.deckId, this.currentCount});

  @override
  State<AddCardSheet> createState() => AddCardSheetState();
}

class AddCardSheetState extends State<AddCardSheet> {
  final _question = TextEditingController();
  final _answer = TextEditingController();
  late int _count = widget.currentCount ?? 0;
  bool _saving = false;
  bool _addedAny = false;
  String? _error;

  bool get _hasKnownCount => widget.currentCount != null;

  Future<void> _save({required bool addAnother}) async {
    if (_hasKnownCount && _count >= kMaxCardsPerDeck) {
      setState(() => _error = 'Deck limit reached ($kMaxCardsPerDeck cards max).');
      return;
    }
    if (_question.text.trim().isEmpty || _answer.text.trim().isEmpty) {
      setState(() => _error = 'Enter both a question and an answer');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await context.read<ApiService>().post('/cards/create', {
        'deck_id': widget.deckId,
        'question': _question.text.trim(),
        'answer': _answer.text.trim(),
      });
      final newCount = (res.data['data']?['card_count'] as num?)?.toInt();
      _addedAny = true;
      if (!mounted) return;
      if (newCount != null) _count = newCount;
      if (addAnother) {
        if (_count >= kMaxCardsPerDeck) {
          showTgSnack(context, 'Card added — reached $kMaxCardsPerDeck card deck limit');
          Navigator.pop(context, true);
          return;
        }
        _question.clear();
        _answer.clear();
        setState(() => _saving = false);
        showTgSnack(context, 'Card added ($_count/$kMaxCardsPerDeck)');
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() {
        _saving = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _addedAny);
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TgSheetHandle(),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('New card', style: tgStyle(19, w: FontWeight.w500)),
                    const Spacer(),
                    if (_hasKnownCount || _count > 0)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: _count >= kMaxCardsPerDeck
                              ? kWarning.withValues(alpha: 0.14)
                              : context.tg.bg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$_count / $kMaxCardsPerDeck cards',
                          style: tgStyle(
                            12,
                            w: FontWeight.w600,
                            color: _count >= kMaxCardsPerDeck ? kWarning : context.tg.sub,
                          ),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      TextField(
                        controller: _question,
                        autofocus: true,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        style: tgStyle(16),
                        decoration: const InputDecoration(labelText: 'Question'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _answer,
                        minLines: 1,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        style: tgStyle(16),
                        decoration: InputDecoration(labelText: 'Answer', errorText: _error, errorMaxLines: 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => _save(addAnother: true),
                      child: const Text('Save & add another'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : () => _save(addAnother: false),
                      child: _saving
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _question.dispose();
    _answer.dispose();
    super.dispose();
  }
}
