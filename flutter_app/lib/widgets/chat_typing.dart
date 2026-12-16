import 'dart:async';
import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../services/api_service.dart';

/// Three bouncing dots, like WhatsApp's "typing…".
class TypingDots extends StatefulWidget {
  final Color color;
  final double size;
  const TypingDots({super.key, required this.color, this.size = 4.5});

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Builder(builder: (_) {
              // Each dot rises in turn.
              final t = (_c.value - i * 0.18) % 1.0;
              final lift = t < 0.4 ? Curves.easeOut.transform(t / 0.4) : (t < 0.8 ? 1 - Curves.easeIn.transform((t - 0.4) / 0.4) : 0.0);
              return Container(
                margin: EdgeInsets.only(left: i == 0 ? 0 : widget.size * 0.55),
                transform: Matrix4.translationValues(0, -lift * widget.size * 0.9, 0),
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.45 + 0.55 * lift),
                ),
              );
            }),
        ]),
      );
}

/// "typing…" / "Ravi is typing…" line for a chat header.
class TypingLabel extends StatelessWidget {
  final String text;
  const TypingLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: tgStyle(13, w: FontWeight.w500, color: kPrimary)),
        ),
        const SizedBox(width: 5),
        const Padding(padding: EdgeInsets.only(top: 5), child: TypingDots(color: kPrimary)),
      ]);
}

/// Tells the server while I type: a ping at most every [_every], and "stopped" after a pause,
/// when the text is cleared or the message is sent. Failures are ignored.
class TypingSender {
  final ApiService api;
  final Map<String, dynamic> target; // {'kind': 'dm', 'peer_id': ..} or {'kind': 'group', 'group_id': ..}
  TypingSender(this.api, this.target);

  static const _every = Duration(seconds: 4);
  static const _pause = Duration(seconds: 5);

  DateTime? _lastSent;
  bool _active = false;
  Timer? _idle;

  void onChanged(String text) {
    if (text.trim().isEmpty) {
      stop();
      return;
    }
    _idle?.cancel();
    _idle = Timer(_pause, stop);
    final now = DateTime.now();
    if (!_active || _lastSent == null || now.difference(_lastSent!) >= _every) {
      _active = true;
      _lastSent = now;
      _post(true);
    }
  }

  void stop() {
    _idle?.cancel();
    if (!_active) return;
    _active = false;
    _lastSent = null;
    _post(false);
  }

  Future<void> _post(bool typing) async {
    try {
      await api.post('/chat/typing', {...target, 'typing': typing});
    } catch (_) {
      // Typing is best-effort.
    }
  }

  void dispose() => stop();
}

/// Who is typing in a chat (from push events and polls). Entries expire on their own.
class TypingWatcher extends ChangeNotifier {
  static const _ttl = Duration(seconds: 7);
  final Map<String, ({String name, DateTime until})> _who = {};
  Timer? _tick;

  List<String> get names => _who.values.map((e) => e.name).toList();
  bool get isEmpty => _who.isEmpty;

  void set(String userId, String name, bool typing) {
    if (userId.isEmpty || userId == ApiService.currentUid) return;
    final had = _who.containsKey(userId);
    if (typing) {
      _who[userId] = (name: name.isEmpty ? 'Someone' : name, until: DateTime.now().add(_ttl));
    } else {
      _who.remove(userId);
    }
    if (typing || had) _changed();
  }

  /// A new message from someone means they stopped typing.
  void clear(String userId) => set(userId, '', false);

  /// Replaces the state with what the server reported in the latest poll.
  void fromServer(List<({String id, String name})> list) {
    final ids = list.map((e) => e.id).toSet();
    final before = _who.keys.toSet();
    _who.removeWhere((k, _) => !ids.contains(k));
    for (final e in list) {
      if (e.id != ApiService.currentUid) _who[e.id] = (name: e.name, until: DateTime.now().add(_ttl));
    }
    if (before.length != _who.length || !before.containsAll(_who.keys)) _changed();
  }

  void _changed() {
    _tick?.cancel();
    if (_who.isNotEmpty) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        final now = DateTime.now();
        final n = _who.length;
        _who.removeWhere((_, v) => v.until.isBefore(now));
        if (_who.length != n) {
          if (_who.isEmpty) _tick?.cancel();
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  /// "typing…" for a DM; "Ravi is typing…", "Ravi and Asha are typing…", "3 people are typing…" for groups.
  String label({required bool group}) {
    final n = names;
    if (n.isEmpty) return '';
    if (!group) return 'typing';
    String first(String s) => s.trim().split(' ').first;
    if (n.length == 1) return '${first(n[0])} is typing';
    if (n.length == 2) return '${first(n[0])} and ${first(n[1])} are typing';
    return '${n.length} people are typing';
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}

/// Parses the server's "typing" list: [{id, name}].
List<({String id, String name})> parseTyping(Object? raw) => [
      if (raw is List)
        for (final e in raw)
          if (e is Map) (id: '${e['id'] ?? ''}', name: '${e['name'] ?? ''}'),
    ];
