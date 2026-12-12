class AiQuota {
  final bool isPro;
  final String plan;
  final String planName;
  final String? billing; // monthly | yearly (Pro only)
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
  // Notes/PDF → flashcards, photo doubts and mock tests have their own allowances.
  final int notesUsed;
  final int notesLimit;
  final int photoUsed;
  final int photoLimit;
  final int mockUsed;
  final int mockLimit;
  final String mockPeriod; // day | week
  final int mockMaxQuestions;
  final DateTime? resetsAt;

  const AiQuota({
    required this.isPro,
    this.plan = 'free',
    this.planName = 'Free',
    this.billing,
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
    this.notesUsed = 0,
    this.notesLimit = 1,
    this.photoUsed = 0,
    this.photoLimit = 2,
    this.mockUsed = 0,
    this.mockLimit = 1,
    this.mockPeriod = 'week',
    this.mockMaxQuestions = 10,
    this.resetsAt,
  });

  int remainingFor(String? kind) => switch (kind) {
        'chat' => chatRemaining,
        'deck' => deckRemaining,
        'quiz' => quizRemaining,
        'notes' => (notesLimit - notesUsed).clamp(0, notesLimit),
        'photo' => (photoLimit - photoUsed).clamp(0, photoLimit),
        'mock' => (mockLimit - mockUsed).clamp(0, mockLimit),
        _ => remaining,
      };

  int limitFor(String? kind) => switch (kind) {
        'chat' => chatLimit,
        'deck' => deckLimit,
        'quiz' => quizLimit,
        'notes' => notesLimit,
        'photo' => photoLimit,
        'mock' => mockLimit,
        _ => limit,
      };

  int usedFor(String? kind) => switch (kind) {
        'chat' => chatUsed,
        'deck' => deckUsed,
        'quiz' => quizUsed,
        'notes' => notesUsed,
        'photo' => photoUsed,
        'mock' => mockUsed,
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
      'photo' => '$rem/$lim photo doubts left',
      'notes' => '$rem/$lim notes left',
      'mock' => '$rem/$lim tests left this $mockPeriod',
      _ => isPro ? 'Pro · $rem/$lim' : '$rem/$lim AI left',
    };
  }

  String get shortLabel => labelFor(null);

  String get breakdownSummary =>
      '$quizRemaining/$quizLimit quiz · $deckRemaining/$deckLimit cards · $chatRemaining/$chatLimit chats';

  factory AiQuota.fromJson(Map<String, dynamic> json) {
    final isPro = json['is_pro'] == true || json['is_pro'] == 1;
    int n(String k, int def) => (json[k] as num?)?.toInt() ?? def;

    final chatUsed = n('chat_used', 0);
    final chatLimit = n('chat_limit', isPro ? 50 : 10);
    final deckUsed = n('deck_used', 0);
    final deckLimit = n('deck_limit', isPro ? 30 : 5);
    final quizUsed = n('quiz_used', 0);
    final quizLimit = n('quiz_limit', isPro ? 30 : 5);
    final totUsed = n('used', chatUsed + deckUsed + quizUsed);
    final totLimit = n('limit', chatLimit + deckLimit + quizLimit);

    return AiQuota(
      isPro: isPro,
      plan: (json['plan'] ?? (isPro ? 'standard' : 'free')).toString(),
      planName: (json['plan_name'] ?? (isPro ? 'Monthly Standard' : 'Free')).toString(),
      billing: json['billing']?.toString(),
      proExpiresAt: DateTime.tryParse((json['pro_expires_at'] ?? '').toString())?.toLocal(),
      used: totUsed,
      limit: totLimit,
      remaining: n('remaining', (totLimit - totUsed).clamp(0, totLimit)),
      chatUsed: chatUsed,
      chatLimit: chatLimit,
      chatRemaining: n('chat_remaining', (chatLimit - chatUsed).clamp(0, chatLimit)),
      deckUsed: deckUsed,
      deckLimit: deckLimit,
      deckRemaining: n('deck_remaining', (deckLimit - deckUsed).clamp(0, deckLimit)),
      quizUsed: quizUsed,
      quizLimit: quizLimit,
      quizRemaining: n('quiz_remaining', (quizLimit - quizUsed).clamp(0, quizLimit)),
      notesUsed: n('notes_used', 0),
      notesLimit: n('notes_limit', isPro ? 10 : 1),
      photoUsed: n('photo_used', 0),
      photoLimit: n('photo_limit', isPro ? 15 : 2),
      mockUsed: n('mock_used', 0),
      mockLimit: n('mock_limit', isPro ? 5 : 1),
      mockPeriod: (json['mock_period'] ?? (isPro ? 'day' : 'week')).toString(),
      mockMaxQuestions: n('mock_max_questions', isPro ? 100 : 10),
      resetsAt: DateTime.tryParse((json['resets_at'] ?? '').toString())?.toLocal(),
    );
  }
}
