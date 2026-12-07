class AiQuota {
  final bool isPro;
  final int used;
  final int? limit;
  final int? remaining;
  final int chatUsed;
  final int deckUsed;
  final int quizUsed;
  final DateTime? resetsAt;

  const AiQuota({
    required this.isPro,
    required this.used,
    this.limit,
    this.remaining,
    this.chatUsed = 0,
    this.deckUsed = 0,
    this.quizUsed = 0,
    this.resetsAt,
  });

  bool get exhausted => !isPro && (remaining ?? 0) <= 0;

  bool get low => !isPro && (remaining ?? 99) <= 3 && !exhausted;

  double get fraction {
    if (isPro || limit == null || limit! <= 0) return 0;
    return (used / limit!).clamp(0.0, 1.0);
  }

  String get shortLabel {
    if (isPro) return 'Pro · Unlimited AI';
    return '$remaining/${limit ?? 15} AI left';
  }

  factory AiQuota.fromJson(Map<String, dynamic> json) => AiQuota(
        isPro: json['is_pro'] == true || json['is_pro'] == 1,
        used: (json['used'] as num?)?.toInt() ?? 0,
        limit: (json['limit'] as num?)?.toInt(),
        remaining: (json['remaining'] as num?)?.toInt(),
        chatUsed: (json['chat_used'] as num?)?.toInt() ?? 0,
        deckUsed: (json['deck_used'] as num?)?.toInt() ?? 0,
        quizUsed: (json['quiz_used'] as num?)?.toInt() ?? 0,
        resetsAt: DateTime.tryParse((json['resets_at'] ?? '').toString())?.toLocal(),
      );
}
