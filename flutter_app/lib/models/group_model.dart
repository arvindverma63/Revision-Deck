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
  // Latest message preview for the groups list (null when the group has no messages yet).
  final String? lastMessage;
  final String? lastType;
  final String? lastUserName;
  final bool lastFromMe;
  final DateTime? lastAt;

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
    this.lastMessage,
    this.lastType,
    this.lastUserName,
    this.lastFromMe = false,
    this.lastAt,
  });

  /// One-line preview like "Riya: anyone done PYQs?" / "You: 📷 Photo" / "📊 Poll".
  String? get lastPreview {
    if (lastAt == null) return null;
    final body = switch (lastType) {
      'image' => '📷 Photo${(lastMessage ?? '').trim().isNotEmpty ? ' · ${lastMessage!.trim()}' : ''}',
      'poll' => '📊 ${(lastMessage ?? '').trim().isNotEmpty ? lastMessage!.trim() : 'Poll'}',
      _ => (lastMessage ?? '').replaceAll(RegExp(r'\s+'), ' ').trim(),
    };
    final who = lastFromMe ? 'You' : (lastUserName ?? '').split(' ').first;
    return who.isEmpty ? body : '$who: $body';
  }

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
        lastMessage: lastMessage,
        lastType: lastType,
        lastUserName: lastUserName,
        lastFromMe: lastFromMe,
        lastAt: lastAt,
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
      memberCount: int.tryParse('${json['member_count'] ?? 0}') ?? 0,
      lastMessage: json['last_message']?.toString(),
      lastType: json['last_type']?.toString(),
      lastUserName: json['last_user_name']?.toString(),
      lastFromMe: json['last_from_me'] == true,
      lastAt: DateTime.tryParse('${json['last_at'] ?? ''}')?.toLocal(),
    );
  }
}
