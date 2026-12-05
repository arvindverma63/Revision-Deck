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
        id: json['id'] as int,
        deckId: json['deck_id'] as int,
        question: json['question'] as String,
        answer: json['answer'] as String,
        difficulty: json['difficulty'] ?? 'medium',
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
    this.creatorName,
    this.sessions = 0,
    this.lastPracticedAt,
    this.lastScore,
  });

  factory DeckModel.fromJson(Map<String, dynamic> json) => DeckModel(
        id: json['id'] as int,
        userId: json['user_id'] as String,
        title: json['title'] as String,
        exam: json['exam'] ?? '',
        subject: json['subject'] ?? '',
        isPublic: json['is_public'] == 1 || json['is_public'] == true,
        cardCount: json['card_count'] ?? 0,
        creatorName: json['creator_name'] as String?,
        sessions: (json['sessions'] as num?)?.toInt() ?? 0,
        lastPracticedAt: json['last_practiced_at'] is String
            ? DateTime.tryParse(json['last_practiced_at'] as String)?.toLocal()
            : null,
        lastScore: (json['last_score'] as num?)?.toInt(),
      );
}
