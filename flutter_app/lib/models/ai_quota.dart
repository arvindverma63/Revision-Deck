class AiQuota {
  final bool isPro;
  final String plan;
  final String planName;
  final DateTime? proExpiresAt;
  final int used;
  final int limit;
  final int remaining;
  final int chatUsed;
  final int chatLimit;
  final int chatRemaining;
  final int deckUsed;
  final int deckLimit;
  final int deckRemaining;
  final int quizUsed;
  final int quizLimit;
  final int quizRemaining;
  final DateTime? resetsAt;

  const AiQuota({
    required this.isPro,
    this.plan = 'free',
    this.planName = 'Free',
    this.proExpiresAt,
    required this.used,
    required this.limit,
    required this.remaining,
    this.chatUsed = 0,
    this.chatLimit = 10,
    this.chatRemaining = 10,
    this.deckUsed = 0,
    this.deckLimit = 5,
    this.deckRemaining = 5,
    this.quizUsed = 0,
    this.quizLimit = 5,
    this.quizRemaining = 5,
    this.resetsAt,
  });

  int remainingFor(String? kind) => switch (kind) {
        'chat' => chatRemaining,
        'deck' => deckRemaining,
        'quiz' => quizRemaining,
        _ => remaining,
      };

  int limitFor(String? kind) => switch (kind) {
        'chat' => chatLimit,
        'deck' => deckLimit,
        'quiz' => quizLimit,
        _ => limit,
      };

  int usedFor(String? kind) => switch (kind) {
        'chat' => chatUsed,
        'deck' => deckUsed,
        'quiz' => quizUsed,
        _ => used,
      };

  bool isExhaustedFor(String? kind) => remainingFor(kind) <= 0;

  bool isLowFor(String? kind) {
    final rem = remainingFor(kind);
    final lim = limitFor(kind);
    return rem > 0 && rem <= (lim >= 30 ? 5 : 2);
  }

  bool get exhausted => isExhaustedFor(null);
  bool get low => isLowFor(null);

  double fractionFor(String? kind) {
    final lim = limitFor(kind);
    if (lim <= 0) return 0;
    return (usedFor(kind) / lim).clamp(0.0, 1.0);
  }

  double get fraction => fractionFor(null);

  String labelFor(String? kind) {
    final rem = remainingFor(kind);
    final lim = limitFor(kind);
    return switch (kind) {
      'chat' => '$rem/$lim chats left',
      'deck' => '$rem/$lim cards left',
      'quiz' => '$rem/$lim quizzes left',
      _ => isPro ? 'Standard · $rem/$lim' : '$rem/$lim AI left',
    };
  }

  String get shortLabel => labelFor(null);

  String get breakdownSummary =>
      '$quizRemaining/$quizLimit quiz · $deckRemaining/$deckLimit cards · $chatRemaining/$chatLimit chats';

  factory AiQuota.fromJson(Map<String, dynamic> json) {
    final isPro = json['is_pro'] == true || json['is_pro'] == 1;
    final defChat = isPro ? 50 : 10;
    final defDeck = isPro ? 30 : 5;
    final defQuiz = isPro ? 30 : 5;

    final chatUsed = (json['chat_used'] as num?)?.toInt() ?? 0;
    final chatLimit = (json['chat_limit'] as num?)?.toInt() ?? defChat;
    final chatRem = (json['chat_remaining'] as num?)?.toInt() ?? (chatLimit - chatUsed).clamp(0, chatLimit);

    final deckUsed = (json['deck_used'] as num?)?.toInt() ?? 0;
    final deckLimit = (json['deck_limit'] as num?)?.toInt() ?? defDeck;
    final deckRem = (json['deck_remaining'] as num?)?.toInt() ?? (deckLimit - deckUsed).clamp(0, deckLimit);

    final quizUsed = (json['quiz_used'] as num?)?.toInt() ?? 0;
    final quizLimit = (json['quiz_limit'] as num?)?.toInt() ?? defQuiz;
    final quizRem = (json['quiz_remaining'] as num?)?.toInt() ?? (quizLimit - quizUsed).clamp(0, quizLimit);

    final totUsed = (json['used'] as num?)?.toInt() ?? (chatUsed + deckUsed + quizUsed);
    final totLimit = (json['limit'] as num?)?.toInt() ?? (chatLimit + deckLimit + quizLimit);
    final totRem = (json['remaining'] as num?)?.toInt() ?? (totLimit - totUsed).clamp(0, totLimit);

    return AiQuota(
      isPro: isPro,
      plan: (json['plan'] ?? (isPro ? 'standard' : 'free')).toString(),
      planName: (json['plan_name'] ?? (isPro ? 'Monthly Standard' : 'Free')).toString(),
      proExpiresAt: DateTime.tryParse((json['pro_expires_at'] ?? '').toString())?.toLocal(),
      used: totUsed,
      limit: totLimit,
      remaining: totRem,
      chatUsed: chatUsed,
      chatLimit: chatLimit,
      chatRemaining: chatRem,
      deckUsed: deckUsed,
      deckLimit: deckLimit,
      deckRemaining: deckRem,
      quizUsed: quizUsed,
      quizLimit: quizLimit,
      quizRemaining: quizRem,
      resetsAt: DateTime.tryParse((json['resets_at'] ?? '').toString())?.toLocal(),
    );
  }
}
