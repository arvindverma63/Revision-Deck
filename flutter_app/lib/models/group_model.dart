class GroupModel {
  final int id;
  final String name;
  final String exam;
  final String creatorId;
  final String? firestoreId;
  final int streak;
  final int memberCount;

  const GroupModel({
    required this.id,
    required this.name,
    required this.exam,
    required this.creatorId,
    this.firestoreId,
    this.streak = 0,
    this.memberCount = 0,
  });

  factory GroupModel.fromJson(Map<String, dynamic> json) => GroupModel(
        id: json['id'] as int,
        name: json['name'] as String,
        exam: json['exam'] ?? '',
        creatorId: json['creator_id'] as String? ?? '',
        firestoreId: json['firestore_id'] as String?,
        streak: json['streak'] ?? 0,
        memberCount: json['member_count'] ?? 0,
      );
}
