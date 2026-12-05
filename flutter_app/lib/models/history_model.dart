import 'deck_model.dart';

class PracticeSession {
  final int id;
  final int known;
  final int total;
  final int durationSec;
  final bool reviewRound;
  final DateTime createdAt;
  final DeckModel? deck;

  const PracticeSession({
    required this.id,
    required this.known,
    required this.total,
    required this.durationSec,
    required this.reviewRound,
    required this.createdAt,
    this.deck,
  });

  factory PracticeSession.fromJson(Map<String, dynamic> j) => PracticeSession(
        id: (j['id'] as num).toInt(),
        known: (j['known'] as num).toInt(),
        total: (j['total'] as num).toInt(),
        durationSec: (j['duration_sec'] as num?)?.toInt() ?? 0,
        reviewRound: j['review_round'] == true || j['review_round'] == 1,
        createdAt: DateTime.tryParse((j['created_at'] ?? '') as String)?.toLocal() ?? DateTime.now(),
        deck: j['deck'] is Map ? DeckModel.fromJson(Map<String, dynamic>.from(j['deck'] as Map)) : null,
      );

  int get percent => total == 0 ? 0 : (known * 100 / total).round();
}

class PracticeSummary {
  final int sessions;
  final int cards;
  final int known;
  final int seconds;

  const PracticeSummary({this.sessions = 0, this.cards = 0, this.known = 0, this.seconds = 0});

  factory PracticeSummary.fromJson(Map<String, dynamic> j) => PracticeSummary(
        sessions: (j['sessions'] as num?)?.toInt() ?? 0,
        cards: (j['cards'] as num?)?.toInt() ?? 0,
        known: (j['known'] as num?)?.toInt() ?? 0,
        seconds: (j['seconds'] as num?)?.toInt() ?? 0,
      );

  int get accuracy => cards == 0 ? 0 : (known * 100 / cards).round();
}

/// Consecutive local days (ending today or yesterday) that have at least one session.
int dayStreak(Iterable<DateTime> sessionTimes, {DateTime? now}) {
  final days = sessionTimes.map((t) => DateTime(t.year, t.month, t.day)).toSet();
  final today = now ?? DateTime.now();
  var day = DateTime(today.year, today.month, today.day);
  if (!days.contains(day)) day = day.subtract(const Duration(days: 1));
  var streak = 0;
  while (days.contains(day)) {
    streak++;
    day = day.subtract(const Duration(days: 1));
  }
  return streak;
}

/// Cards reviewed per local day for the last [days] days, oldest first.
List<int> cardsPerDay(Iterable<PracticeSession> sessions, {int days = 7, DateTime? now}) {
  final today = now ?? DateTime.now();
  final start = DateTime(today.year, today.month, today.day).subtract(Duration(days: days - 1));
  final counts = List<int>.filled(days, 0);
  for (final s in sessions) {
    final d = DateTime(s.createdAt.year, s.createdAt.month, s.createdAt.day);
    final idx = d.difference(start).inDays;
    if (idx >= 0 && idx < days) counts[idx] += s.total;
  }
  return counts;
}

String formatDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final m = seconds ~/ 60;
  if (m < 60) return '${m}m ${seconds % 60}s';
  return '${m ~/ 60}h ${m % 60}m';
}

class AiChat {
  final int id;
  final String topic;
  final String exam;
  final DateTime updatedAt;
  final int messageCount;
  final String preview;

  const AiChat({
    required this.id,
    required this.topic,
    required this.exam,
    required this.updatedAt,
    required this.messageCount,
    required this.preview,
  });

  factory AiChat.fromJson(Map<String, dynamic> j) => AiChat(
        id: (j['id'] as num).toInt(),
        topic: (j['topic'] ?? 'Chat') as String,
        exam: (j['exam'] ?? '') as String,
        updatedAt: DateTime.tryParse((j['updated_at'] ?? '') as String)?.toLocal() ?? DateTime.now(),
        messageCount: (j['message_count'] as num?)?.toInt() ?? 0,
        preview: (j['preview'] ?? '') as String,
      );

  AiChat renamed(String t) => AiChat(
      id: id, topic: t, exam: exam, updatedAt: updatedAt, messageCount: messageCount, preview: preview);
}
