class GroupModel {
  final int id;
  final String name;
  final String exam;
  final String creatorId;
  final String? firestoreId;
  final String? avatarUrl;
  final String? inviteCode;
  final String? inviteLink;
  final int streak;
  final int memberCount;

  const GroupModel({
    required this.id,
    required this.name,
    required this.exam,
    required this.creatorId,
    this.firestoreId,
    this.avatarUrl,
    this.inviteCode,
    this.inviteLink,
    this.streak = 0,
    this.memberCount = 0,
  });

  GroupModel copyWith({
    String? name,
    String? exam,
    String? avatarUrl,
    String? inviteCode,
    String? inviteLink,
    int? streak,
    int? memberCount,
  }) =>
      GroupModel(
        id: id,
        name: name ?? this.name,
        exam: exam ?? this.exam,
        creatorId: creatorId,
        firestoreId: firestoreId,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        inviteCode: inviteCode ?? this.inviteCode,
        inviteLink: inviteLink ?? this.inviteLink,
        streak: streak ?? this.streak,
        memberCount: memberCount ?? this.memberCount,
      );

  factory GroupModel.fromJson(Map<String, dynamic> json) {
    final av = (json['avatar_url'] ?? '').toString().trim();
    final code = (json['invite_code'] ?? '').toString().trim();
    final link = (json['invite_link'] ?? '').toString().trim();
    return GroupModel(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      exam: (json['exam'] ?? '').toString(),
      creatorId: (json['creator_id'] ?? '').toString(),
      firestoreId: json['firestore_id'] as String?,
      avatarUrl: av.isEmpty ? null : av,
      inviteCode: code.isEmpty ? null : code,
      inviteLink: link.isEmpty ? null : link,
      streak: (json['streak'] as num?)?.toInt() ?? 0,
      memberCount: (json['member_count'] as num?)?.toInt() ?? 0,
    );
  }
}
