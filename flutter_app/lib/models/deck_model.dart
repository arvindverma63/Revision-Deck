const int kMaxCardsPerDeck = 100;

class CardModel {
  final int id;
  final int deckId;
  final String question;
  final String answer;
  final String difficulty;

  const CardModel({
    required this.id,
    required this.deckId,
    required this.question,
    required this.answer,
    this.difficulty = 'medium',
  });

  factory CardModel.fromJson(Map<String, dynamic> json) => CardModel(
        id: (json['id'] as num).toInt(),
        deckId: (json['deck_id'] as num).toInt(),
        question: json['question'] as String,
        answer: json['answer'] as String,
        difficulty: (json['difficulty'] as String?) ?? 'medium',
      );
}

class DeckModel {
  final int id;
  final String userId;
  final String title;
  final String exam;
  final String subject;
  final bool isPublic;
  final int cardCount;
  final int? boxId;
  final String? boxName;
  final String? creatorName;
  final int sessions;
  final DateTime? lastPracticedAt;
  final int? lastScore;

  const DeckModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.exam,
    required this.subject,
    required this.isPublic,
    required this.cardCount,
    this.boxId,
    this.boxName,
    this.creatorName,
    this.sessions = 0,
    this.lastPracticedAt,
    this.lastScore,
  });

  int get remainingCardSlots => (kMaxCardsPerDeck - cardCount).clamp(0, kMaxCardsPerDeck);
  bool get isAtCardLimit => cardCount >= kMaxCardsPerDeck;

  factory DeckModel.fromJson(Map<String, dynamic> json) => DeckModel(
        id: (json['id'] as num).toInt(),
        userId: json['user_id'] as String,
        title: json['title'] as String,
        exam: (json['exam'] as String?) ?? '',
        subject: (json['subject'] as String?) ?? '',
        isPublic: json['is_public'] == 1 || json['is_public'] == true,
        cardCount: (json['card_count'] as num?)?.toInt() ?? 0,
        boxId: (json['box_id'] as num?)?.toInt(),
        boxName: json['box_name'] as String?,
        creatorName: json['creator_name'] as String?,
        sessions: (json['sessions'] as num?)?.toInt() ?? 0,
        lastPracticedAt: json['last_practiced_at'] is String
            ? DateTime.tryParse(json['last_practiced_at'] as String)?.toLocal()
            : null,
        lastScore: (json['last_score'] as num?)?.toInt(),
      );
}

class DeckBoxModel {
  final int id;
  final String userId;
  final String name;
  final String subject;
  final String exam;
  final String description;
  final bool isPublic;
  final String shareCode;
  final String shareLink;
  final int deckCount;
  final int totalCards;
  final String creatorName;
  final bool isOwner;
  final DateTime? createdAt;

  const DeckBoxModel({
    required this.id,
    required this.userId,
    required this.name,
    this.subject = '',
    this.exam = '',
    this.description = '',
    this.isPublic = false,
    this.shareCode = '',
    this.shareLink = '',
    this.deckCount = 0,
    this.totalCards = 0,
    this.creatorName = '',
    this.isOwner = false,
    this.createdAt,
  });

  factory DeckBoxModel.fromJson(Map<String, dynamic> json) => DeckBoxModel(
        id: (json['id'] as num).toInt(),
        userId: (json['user_id'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        subject: (json['subject'] as String?) ?? '',
        exam: (json['exam'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        isPublic: json['is_public'] == 1 || json['is_public'] == true,
        shareCode: (json['share_code'] as String?) ?? '',
        shareLink: (json['share_link'] as String?) ?? '',
        deckCount: (json['deck_count'] as num?)?.toInt() ?? 0,
        totalCards: (json['total_cards'] as num?)?.toInt() ?? 0,
        creatorName: (json['creator_name'] as String?) ?? '',
        isOwner: json['is_owner'] == true || json['is_owner'] == 1,
        createdAt: json['created_at'] is String
            ? DateTime.tryParse(json['created_at'] as String)?.toLocal()
            : null,
      );
}
