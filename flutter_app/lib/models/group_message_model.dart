class GroupMessage {
  final int id;
  final int groupId;
  final String userId;
  final String userName;
  final String message;
  final DateTime createdAt;
  final bool pending;

  const GroupMessage({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.userName,
    required this.message,
    required this.createdAt,
    this.pending = false,
  });

  factory GroupMessage.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawGroupId = json['group_id'];
    final parsedDate = DateTime.tryParse((json['created_at'] ?? '').toString());
    return GroupMessage(
      id: rawId is num ? rawId.toInt() : int.tryParse(rawId.toString()) ?? 0,
      groupId: rawGroupId is num ? rawGroupId.toInt() : int.tryParse(rawGroupId.toString()) ?? 0,
      userId: (json['user_id'] ?? '').toString(),
      userName: ((json['user_name'] ?? '').toString().trim().isEmpty)
          ? 'Student'
          : json['user_name'].toString(),
      message: (json['message'] ?? '').toString(),
      createdAt: (parsedDate ?? DateTime.now()).toLocal(),
    );
  }

  /// Parses a realtime FCM data payload into a GroupMessage, or returns null if invalid.
  static GroupMessage? fromFcmData(Map<String, dynamic> data) {
    if (data['type'] != 'group_chat') return null;
    final id = int.tryParse((data['message_id'] ?? '').toString()) ?? 0;
    final groupId = int.tryParse((data['group_id'] ?? '').toString()) ?? 0;
    final text = (data['message'] ?? '').toString();
    if (id <= 0 || groupId <= 0 || text.isEmpty) return null;
    final parsedDate = DateTime.tryParse((data['created_at'] ?? '').toString());
    final name = (data['user_name'] ?? '').toString().trim();
    return GroupMessage(
      id: id,
      groupId: groupId,
      userId: (data['user_id'] ?? '').toString(),
      userName: name.isEmpty ? 'Student' : name,
      message: text,
      createdAt: (parsedDate ?? DateTime.now()).toLocal(),
    );
  }

  /// Deduplicates confirmed messages by id, sorts ascending, and keeps pending messages at the end.
  static List<GroupMessage> mergeMessages(List<GroupMessage> existing, List<GroupMessage> incoming) {
    final byId = <int, GroupMessage>{};
    final pendingList = <GroupMessage>[];

    for (final m in existing) {
      if (m.pending || m.id <= 0) {
        pendingList.add(m);
      } else {
        byId[m.id] = m;
      }
    }
    for (final m in incoming) {
      if (m.id > 0 && !m.pending) {
        byId[m.id] = m;
      }
    }

    final confirmed = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    return [...confirmed, ...pendingList];
  }
}
