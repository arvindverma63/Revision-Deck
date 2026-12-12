import 'deck_model.dart';

const kDeckLevels = {
  'easy': 'Easy',
  'medium': 'Medium',
  'hard': 'Hard',
  'mixed': 'Mixed',
};

const kWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class DeckSchedule {
  final int id;
  final String topic;
  final String exam;
  final String notes;
  final int quantity;
  final String level;
  final String language; // english | hinglish | hindi
  final String frequency; // daily | weekly
  final String localTime; // HH:mm on the device that created it
  final int? weekday; // 1 = Monday … 7 = Sunday
  final bool active;
  final DateTime? nextRunAt;
  final int? lastDeckId;

  const DeckSchedule({
    required this.id,
    required this.topic,
    required this.exam,
    this.notes = '',
    required this.quantity,
    required this.level,
    this.language = 'english',
    required this.frequency,
    required this.localTime,
    this.weekday,
    required this.active,
    this.nextRunAt,
    this.lastDeckId,
  });

  factory DeckSchedule.fromJson(Map<String, dynamic> j) => DeckSchedule(
        id: (j['id'] as num).toInt(),
        topic: (j['topic'] ?? '') as String,
        exam: (j['exam'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
        quantity: (j['quantity'] as num?)?.toInt() ?? 10,
        level: (j['level'] ?? 'medium') as String,
        language: (j['language'] ?? 'english') as String,
        frequency: (j['frequency'] ?? 'daily') as String,
        localTime: (j['local_time'] ?? '19:00') as String,
        weekday: (j['weekday'] as num?)?.toInt(),
        active: j['active'] == true || j['active'] == 1,
        nextRunAt: j['next_run_at'] != null ? DateTime.tryParse(j['next_run_at'] as String)?.toLocal() : null,
        lastDeckId: (j['last_deck_id'] as num?)?.toInt(),
      );

  int get hour => int.tryParse(localTime.split(':').first) ?? 19;
  int get minute => int.tryParse(localTime.split(':').last) ?? 0;

  String get timeLabel => formatClock(hour, minute);

  String get summary {
    final when = frequency == 'weekly' && weekday != null
        ? 'Every ${kWeekdays[(weekday! - 1).clamp(0, 6)]} · $timeLabel'
        : 'Daily · $timeLabel';
    final lang = language == 'english' ? '' : ' · ${language == 'hindi' ? 'Hindi' : 'Hinglish'}';
    return '$when · $quantity ${kDeckLevels[level]?.toLowerCase() ?? level} cards$lang';
  }

  DeckSchedule copyWith({bool? active}) => DeckSchedule(
        id: id,
        topic: topic,
        exam: exam,
        notes: notes,
        quantity: quantity,
        level: level,
        language: language,
        frequency: frequency,
        localTime: localTime,
        weekday: weekday,
        active: active ?? this.active,
        nextRunAt: nextRunAt,
        lastDeckId: lastDeckId,
      );
}

String formatClock(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final suffix = hour < 12 ? 'AM' : 'PM';
  return '$h12:${minute.toString().padLeft(2, '0')} $suffix';
}

/// Next local occurrence of [hour]:[minute] (on [weekday] 1–7 when weekly), strictly after [from].
DateTime nextOccurrence({required int hour, required int minute, int? weekday, DateTime? from}) {
  final now = from ?? DateTime.now();
  var next = DateTime(now.year, now.month, now.day, hour, minute);
  if (weekday != null) {
    while (next.weekday != weekday || !next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }
  } else if (!next.isAfter(now)) {
    next = next.add(const Duration(days: 1));
  }
  return next;
}

class AppNotification {
  final int id;
  final String type; // deck_ready | error | info
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;
  final DeckModel? deck;
  final NotificationActor? actor; // who caused it (connect requests)
  final String? requestStatus; // connect_request: pending | accepted | rejected

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.deck,
    this.actor,
    this.requestStatus,
  });

  bool get isPendingRequest => type == 'connect_request' && requestStatus == 'pending' && actor != null;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: (j['id'] as num).toInt(),
        type: (j['type'] ?? 'info') as String,
        title: (j['title'] ?? '') as String,
        body: (j['body'] ?? '') as String,
        isRead: j['is_read'] == true || j['is_read'] == 1,
        createdAt: DateTime.tryParse((j['created_at'] ?? '') as String)?.toLocal() ?? DateTime.now(),
        deck: j['deck'] is Map ? DeckModel.fromJson(Map<String, dynamic>.from(j['deck'] as Map)) : null,
        actor: j['actor'] is Map ? NotificationActor.fromJson(Map<String, dynamic>.from(j['actor'] as Map)) : null,
        requestStatus: j['request_status'] as String?,
      );

  AppNotification copyWith({bool? isRead, String? requestStatus}) => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
        deck: deck,
        actor: actor,
        requestStatus: requestStatus ?? this.requestStatus,
      );

  AppNotification markRead() => copyWith(isRead: true);
}

class NotificationActor {
  final String id;
  final String name;
  final String? avatarUrl;
  final String exam;

  const NotificationActor({required this.id, required this.name, this.avatarUrl, this.exam = ''});

  factory NotificationActor.fromJson(Map<String, dynamic> j) => NotificationActor(
        id: '${j['id']}',
        name: (j['name'] ?? 'Student') as String,
        avatarUrl: (j['avatar_url'] as String?)?.isEmpty == true ? null : j['avatar_url'] as String?,
        exam: (j['exam'] ?? '') as String,
      );
}

String timeAgo(DateTime t, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(t);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${t.day}/${t.month}';
}
