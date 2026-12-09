import 'dart:convert';

class GroupPollOption {
  final int index;
  final String text;
  final int votes;

  const GroupPollOption({
    required this.index,
    required this.text,
    this.votes = 0,
  });

  factory GroupPollOption.fromJson(Map<String, dynamic> json) {
    final rawIdx = json['index'];
    final rawVotes = json['votes'];
    return GroupPollOption(
      index: rawIdx is num ? rawIdx.toInt() : int.tryParse(rawIdx.toString()) ?? 0,
      text: (json['text'] ?? '').toString(),
      votes: rawVotes is num ? rawVotes.toInt() : int.tryParse(rawVotes.toString()) ?? 0,
    );
  }
}

class GroupPoll {
  final int id;
  final int groupId;
  final String createdBy;
  final String question;
  final String pollType; // 'poll' | 'quiz'
  final bool allowsMultiple;
  final int totalVoters;
  final List<int> myVotes;
  final int? correctOption;
  final String? explanation;
  final List<GroupPollOption> options;

  const GroupPoll({
    required this.id,
    required this.groupId,
    required this.createdBy,
    required this.question,
    required this.pollType,
    this.allowsMultiple = false,
    this.totalVoters = 0,
    this.myVotes = const [],
    this.correctOption,
    this.explanation,
    required this.options,
  });

  bool get isQuiz => pollType == 'quiz';
  bool get hasVoted => myVotes.isNotEmpty;

  double optionFraction(int votes) {
    if (totalVoters <= 0) return 0;
    return (votes / totalVoters).clamp(0.0, 1.0);
  }

  int optionPercent(int votes) => (optionFraction(votes) * 100).round();

  factory GroupPoll.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawGroupId = json['group_id'];
    final rawVoters = json['total_voters'];
    final rawCorrect = json['correct_option'];
    final rawExp = (json['explanation'] ?? '').toString().trim();
    final rawMy = (json['my_votes'] as List?) ?? const [];
    final rawOpts = (json['options'] as List?) ?? const [];

    return GroupPoll(
      id: rawId is num ? rawId.toInt() : int.tryParse(rawId.toString()) ?? 0,
      groupId: rawGroupId is num ? rawGroupId.toInt() : int.tryParse(rawGroupId.toString()) ?? 0,
      createdBy: (json['created_by'] ?? '').toString(),
      question: (json['question'] ?? '').toString(),
      pollType: (json['poll_type'] ?? 'poll').toString() == 'quiz' ? 'quiz' : 'poll',
      allowsMultiple: json['allows_multiple'] == true || json['allows_multiple'] == 1,
      totalVoters: rawVoters is num ? rawVoters.toInt() : int.tryParse(rawVoters.toString()) ?? 0,
      myVotes: rawMy.map((e) => e is num ? e.toInt() : int.tryParse(e.toString()) ?? -1).where((e) => e >= 0).toList(),
      correctOption: rawCorrect == null
          ? null
          : (rawCorrect is num ? rawCorrect.toInt() : int.tryParse(rawCorrect.toString())),
      explanation: rawExp.isEmpty ? null : rawExp,
      options: rawOpts
          .map((o) => GroupPollOption.fromJson(Map<String, dynamic>.from(o as Map)))
          .toList(),
    );
  }
}

class GeneratedQuizDraft {
  final String question;
  final List<String> options;
  final int correctOption;
  final String explanation;

  const GeneratedQuizDraft({
    required this.question,
    required this.options,
    required this.correctOption,
    required this.explanation,
  });

  factory GeneratedQuizDraft.fromJson(Map<String, dynamic> json) {
    final rawOpts = (json['options'] as List?) ?? const [];
    final rawCorrect = json['correct_option'];
    return GeneratedQuizDraft(
      question: (json['question'] ?? '').toString(),
      options: rawOpts.map((e) => e.toString()).toList(),
      correctOption: rawCorrect is num ? rawCorrect.toInt() : int.tryParse(rawCorrect.toString()) ?? 0,
      explanation: (json['explanation'] ?? '').toString(),
    );
  }
}

/// The quoted message shown above a reply (WhatsApp-style).
class MessageReply {
  final int id;
  final String userId;
  final String userName;
  final String message;
  final String msgType;
  final String? imageUrl;

  const MessageReply({
    required this.id,
    required this.userId,
    required this.userName,
    required this.message,
    this.msgType = 'text',
    this.imageUrl,
  });

  factory MessageReply.of(GroupMessage m) => MessageReply(
        id: m.id,
        userId: m.userId,
        userName: m.userName,
        message: m.poll?.question ?? m.message,
        msgType: m.msgType,
        imageUrl: m.imageUrl,
      );

  /// Accepts a map (API) or a JSON string (FCM data values are strings).
  static MessageReply? tryParse(Object? raw) {
    Object? v = raw;
    if (v is String) {
      if (v.trim().isEmpty) return null;
      try {
        v = jsonDecode(v);
      } catch (_) {
        return null;
      }
    }
    if (v is! Map) return null;
    final id = int.tryParse('${v['id'] ?? ''}') ?? 0;
    if (id <= 0) return null;
    final img = (v['image_url'] ?? '').toString().trim();
    final name = (v['user_name'] ?? '').toString().trim();
    return MessageReply(
      id: id,
      userId: (v['user_id'] ?? '').toString(),
      userName: name.isEmpty ? 'Student' : name,
      message: (v['message'] ?? '').toString(),
      msgType: (v['msg_type'] ?? 'text').toString(),
      imageUrl: img.isEmpty ? null : img,
    );
  }

  bool get isPoll => msgType == 'poll' || msgType == 'quiz';

  /// One-line text for the quote: "📷 Photo", "📊 Question", or the message.
  String get snippet {
    final text = message.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (isPoll) return '📊 ${text.isEmpty ? 'Poll' : text}';
    if (imageUrl != null) return text.isEmpty ? '📷 Photo' : '📷 $text';
    return text;
  }
}

class GroupMessage {
  final int id;
  final int groupId;
  final String userId;
  final String userName;
  final String? userAvatar;
  final String message;
  final String msgType; // 'text' | 'poll' | 'quiz'
  final String? imageUrl;
  final String? localImagePath;
  final GroupPoll? poll;
  final DateTime createdAt;
  final bool pending;
  final bool edited;
  final MessageReply? replyTo;

  const GroupMessage({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.message,
    this.msgType = 'text',
    this.imageUrl,
    this.localImagePath,
    this.poll,
    required this.createdAt,
    this.pending = false,
    this.edited = false,
    this.replyTo,
  });

  GroupMessage copyWith({String? message, GroupPoll? poll, bool? edited, MessageReply? replyTo}) => GroupMessage(
        id: id,
        groupId: groupId,
        userId: userId,
        userName: userName,
        userAvatar: userAvatar,
        message: message ?? this.message,
        msgType: msgType,
        imageUrl: imageUrl,
        localImagePath: localImagePath,
        poll: poll ?? this.poll,
        createdAt: createdAt,
        pending: pending,
        edited: edited ?? this.edited,
        replyTo: replyTo ?? this.replyTo,
      );

  factory GroupMessage.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawGroupId = json['group_id'];
    final parsedDate = DateTime.tryParse((json['created_at'] ?? '').toString());
    final rawImg = (json['image_url'] ?? '').toString().trim();
    final rawAv = (json['user_avatar'] ?? '').toString().trim();
    final rawPoll = json['poll'];
    return GroupMessage(
      id: rawId is num ? rawId.toInt() : int.tryParse(rawId.toString()) ?? 0,
      groupId: rawGroupId is num ? rawGroupId.toInt() : int.tryParse(rawGroupId.toString()) ?? 0,
      userId: (json['user_id'] ?? json['sender_id'] ?? '').toString(),
      userName: ((json['user_name'] ?? '').toString().trim().isEmpty)
          ? 'Student'
          : json['user_name'].toString(),
      userAvatar: rawAv.isEmpty ? null : rawAv,
      message: (json['message'] ?? '').toString(),
      msgType: (json['msg_type'] ?? 'text').toString(),
      imageUrl: rawImg.isEmpty ? null : rawImg,
      poll: rawPoll is Map ? GroupPoll.fromJson(Map<String, dynamic>.from(rawPoll)) : null,
      edited: json['edited'] == true || json['edited'] == 1,
      replyTo: MessageReply.tryParse(json['reply_to']),
      createdAt: (parsedDate ?? DateTime.now()).toLocal(),
    );
  }

  /// Parses a realtime FCM data payload into a GroupMessage, or returns null if invalid.
  static GroupMessage? fromFcmData(Map<String, dynamic> data) {
    if (data['type'] != 'group_chat') return null;
    final msgType = (data['msg_type'] ?? 'text').toString();
    // Poll/quiz creations carry structured options/metadata in MySQL, so the caller syncs via after_id.
    if (msgType == 'poll' || msgType == 'quiz') return null;

    final id = int.tryParse((data['message_id'] ?? '').toString()) ?? 0;
    final groupId = int.tryParse((data['group_id'] ?? '').toString()) ?? 0;
    final text = (data['message'] ?? '').toString();
    final rawImg = (data['image_url'] ?? '').toString().trim();
    final imageUrl = rawImg.isEmpty ? null : rawImg;
    if (id <= 0 || groupId <= 0 || (text.isEmpty && imageUrl == null)) return null;
    final parsedDate = DateTime.tryParse((data['created_at'] ?? '').toString());
    final name = (data['user_name'] ?? '').toString().trim();
    return GroupMessage(
      id: id,
      groupId: groupId,
      userId: (data['user_id'] ?? '').toString(),
      userName: name.isEmpty ? 'Student' : name,
      message: text,
      msgType: msgType,
      imageUrl: imageUrl,
      replyTo: MessageReply.tryParse(data['reply_to']),
      createdAt: (parsedDate ?? DateTime.now()).toLocal(),
    );
  }

  /// Parses a realtime 1-on-1 DM FCM data payload into a GroupMessage, or returns null.
  static GroupMessage? fromDmFcmData(Map<String, dynamic> data) {
    final type = data['type']?.toString();
    if (type != 'direct_chat' && type != 'direct_chat_edit') return null;
    final id = int.tryParse((data['message_id'] ?? '').toString()) ?? 0;
    final text = (data['message'] ?? '').toString();
    final rawImg = (data['image_url'] ?? '').toString().trim();
    final imageUrl = rawImg.isEmpty ? null : rawImg;
    final senderId = (data['sender_id'] ?? '').toString();
    if (id <= 0 || senderId.isEmpty || (text.isEmpty && imageUrl == null)) return null;
    final parsedDate = DateTime.tryParse((data['created_at'] ?? '').toString());
    final name = (data['user_name'] ?? '').toString().trim();
    final av = (data['user_avatar'] ?? '').toString().trim();
    return GroupMessage(
      id: id,
      groupId: 0,
      userId: senderId,
      userName: name.isEmpty ? 'Student' : name,
      userAvatar: av.isEmpty ? null : av,
      message: text,
      imageUrl: imageUrl,
      edited: type == 'direct_chat_edit' || data['edited'] == '1' || data['edited'] == true,
      replyTo: MessageReply.tryParse(data['reply_to']),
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
        // Keep a known quote if an update (edit push, older server) arrives without one.
        final prev = byId[m.id];
        byId[m.id] = (m.replyTo == null && prev?.replyTo != null) ? m.copyWith(replyTo: prev!.replyTo) : m;
      }
    }

    final confirmed = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    return [...confirmed, ...pendingList];
  }

  static List<GroupMessage> applyUpdatedPolls(List<GroupMessage> messages, List<GroupPoll> updated) {
    if (updated.isEmpty) return messages;
    final byPollId = {for (final p in updated) p.id: p};
    var changed = false;
    final next = messages.map((m) {
      final pid = m.poll?.id;
      if (pid != null && byPollId.containsKey(pid)) {
        changed = true;
        return m.copyWith(poll: byPollId[pid]);
      }
      return m;
    }).toList();
    return changed ? next : messages;
  }
}
