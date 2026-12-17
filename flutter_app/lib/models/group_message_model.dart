import 'dart:convert';
import 'dart:typed_data';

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
      correctOption:
          rawCorrect == null ? null : (rawCorrect is num ? rawCorrect.toInt() : int.tryParse(rawCorrect.toString())),
      explanation: rawExp.isEmpty ? null : rawExp,
      options: rawOpts.map((o) => GroupPollOption.fromJson(Map<String, dynamic>.from(o as Map))).toList(),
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
        message: m.poll?.question ?? ((m.message.isEmpty && m.media?.kind == 'file') ? m.media!.name : m.message),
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
    if (msgType == 'video') return '🎬 ${text.isEmpty ? 'Video' : text}';
    if (msgType == 'file') return '📎 ${text.isEmpty ? 'File' : text}';
    if (imageUrl != null) return text.isEmpty ? '📷 Photo' : '📷 $text';
    return text;
  }
}

/// One emoji on a message, WhatsApp-style (one reaction per person per message).
class MessageReaction {
  final String emoji;
  final int count;
  final bool mine;
  final List<({String id, String name})> users;

  const MessageReaction({required this.emoji, required this.count, this.mine = false, this.users = const []});

  factory MessageReaction.fromJson(Map<String, dynamic> j) {
    final rawUsers = (j['users'] as List?) ?? const [];
    return MessageReaction(
      emoji: (j['emoji'] ?? '').toString(),
      count: int.tryParse('${j['count'] ?? 0}') ?? 0,
      mine: j['mine'] == true || j['mine'] == 1,
      users: [
        for (final u in rawUsers)
          if (u is Map) (id: (u['id'] ?? '').toString(), name: (u['name'] ?? 'Student').toString()),
      ],
    );
  }

  static List<MessageReaction> listFrom(Object? raw) => raw is List
      ? [
          for (final r in raw)
            if (r is Map) MessageReaction.fromJson(Map<String, dynamic>.from(r)),
        ].where((r) => r.emoji.isNotEmpty && r.count > 0).toList()
      : const [];

  /// Parses the API's `reactions` map ({"12": [...]}); an empty map may arrive as a JSON list.
  static Map<int, List<MessageReaction>> mapFrom(Object? raw) {
    final out = <int, List<MessageReaction>>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        final id = int.tryParse('$k') ?? 0;
        if (id > 0) out[id] = listFrom(v);
      });
    }
    return out;
  }

  /// My reaction after tapping [emoji]: the same emoji removes it, another one replaces it.
  static List<MessageReaction> toggled(
    List<MessageReaction> list,
    String emoji, {
    required String myId,
    required String myName,
  }) {
    final previous = list.where((r) => r.mine).map((r) => r.emoji).firstOrNull;
    final next = <MessageReaction>[];
    for (final r in list) {
      if (r.mine) {
        final users = r.users.where((u) => u.id != myId).toList();
        if (r.count > 1) next.add(MessageReaction(emoji: r.emoji, count: r.count - 1, users: users));
      } else {
        next.add(r);
      }
    }
    if (previous != emoji) {
      final i = next.indexWhere((r) => r.emoji == emoji);
      final me = (id: myId, name: myName);
      if (i >= 0) {
        final r = next[i];
        next[i] = MessageReaction(emoji: emoji, count: r.count + 1, mine: true, users: [...r.users, me]);
      } else {
        next.add(MessageReaction(emoji: emoji, count: 1, mine: true, users: [me]));
      }
    }
    next.sort((a, b) => b.count.compareTo(a.count));
    return next;
  }
}

/// Delivery state of my own message: one grey tick, two grey ticks, two blue ticks.
enum MessageStatus { pending, sent, delivered, read }

/// How far the other side has received / read my messages (ids are increasing).
class ChatReceipts {
  final int deliveredUpTo;
  final int readUpTo;
  const ChatReceipts({this.deliveredUpTo = 0, this.readUpTo = 0});

  static ChatReceipts? tryParse(Object? raw) => raw is Map
      ? ChatReceipts(
          deliveredUpTo: int.tryParse('${raw['delivered_up_to'] ?? 0}') ?? 0,
          readUpTo: int.tryParse('${raw['read_up_to'] ?? 0}') ?? 0,
        )
      : null;

  MessageStatus statusOf(GroupMessage m) {
    if (m.pending || m.id <= 0) return MessageStatus.pending;
    if (m.id <= readUpTo) return MessageStatus.read;
    if (m.id <= deliveredUpTo) return MessageStatus.delivered;
    return MessageStatus.sent;
  }

  @override
  bool operator ==(Object other) =>
      other is ChatReceipts && other.deliveredUpTo == deliveredUpTo && other.readUpTo == readUpTo;

  @override
  int get hashCode => Object.hash(deliveredUpTo, readUpTo);
}

/// The other person's online state in a DM. [hidden] when either side turned "last seen" off.
class ChatPresence {
  final bool online;
  final DateTime? lastSeen;
  final bool hidden;
  const ChatPresence({this.online = false, this.lastSeen, this.hidden = true});

  static ChatPresence? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final seen = DateTime.tryParse('${raw['last_seen'] ?? ''}');
    return ChatPresence(
      online: raw['online'] == true,
      lastSeen: seen?.toLocal(),
      hidden: raw['hidden'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChatPresence && other.online == online && other.lastSeen == lastSeen && other.hidden == hidden;

  @override
  int get hashCode => Object.hash(online, lastSeen, hidden);
}

/// A chat video or file. The server keeps [url] for 2 days ([expiresAt]); after that only these
/// details and the tiny [thumb] remain, and phones that saved a copy keep playing it from storage.
class ChatMedia {
  final int id;
  final String kind; // 'video' | 'file'
  final String name;
  final String mime;
  final int size;
  final int? durationMs;
  final int? width;
  final int? height;

  /// Small base64 JPEG preview (videos).
  final String? thumb;
  final String? url;
  final DateTime? expiresAt;
  final bool expired;

  const ChatMedia({
    required this.id,
    required this.kind,
    required this.name,
    this.mime = 'application/octet-stream',
    this.size = 0,
    this.durationMs,
    this.width,
    this.height,
    this.thumb,
    this.url,
    this.expiresAt,
    this.expired = false,
  });

  bool get isVideo => kind == 'video';

  /// Downloadable right now (server copy still there).
  bool get available => !expired && url != null && (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  Uint8List? get thumbBytes {
    final t = thumb;
    if (t == null || t.isEmpty) return null;
    try {
      return base64Decode(t);
    } catch (_) {
      return null;
    }
  }

  double? get aspectRatio {
    final w = width, h = height;
    if (w == null || h == null || w <= 0 || h <= 0) return null;
    return w / h;
  }

  String get extension {
    final dot = name.lastIndexOf('.');
    return (dot < 0 || dot == name.length - 1) ? '' : name.substring(dot + 1).toLowerCase();
  }

  static ChatMedia? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = int.tryParse('${raw['id'] ?? ''}') ?? 0;
    if (id <= 0) return null;
    int? optInt(Object? v) {
      final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
      return (n == null || n <= 0) ? null : n;
    }

    final url = (raw['url'] ?? '').toString().trim();
    final thumb = (raw['thumb'] ?? '').toString().trim();
    return ChatMedia(
      id: id,
      kind: raw['kind'] == 'video' ? 'video' : 'file',
      name: (raw['name'] ?? '').toString().trim().isEmpty ? 'file' : raw['name'].toString().trim(),
      mime: (raw['mime'] ?? 'application/octet-stream').toString(),
      size: optInt(raw['size']) ?? 0,
      durationMs: optInt(raw['duration_ms']),
      width: optInt(raw['width']),
      height: optInt(raw['height']),
      thumb: thumb.isEmpty ? null : thumb,
      url: url.isEmpty ? null : url,
      expiresAt: DateTime.tryParse('${raw['expires_at'] ?? ''}')?.toLocal(),
      expired: raw['expired'] == true || raw['expired'] == 1,
    );
  }
}

/// "3.4 MB", "820 KB", "12 B".
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  final mb = bytes / (1024 * 1024);
  return '${mb < 10 ? mb.toStringAsFixed(1) : mb.round()} MB';
}

/// "0:07", "12:30", "1:02:03".
String formatMediaDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes.remainder(60), s = d.inSeconds.remainder(60);
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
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
  final List<MessageReaction> reactions;

  /// A video or file (kept on the server for 2 days; phones keep their own copy).
  final ChatMedia? media;

  /// Original author's name when this message was forwarded ("Forwarded from Riya").
  final String? forwardedFrom;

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
    this.reactions = const [],
    this.media,
    this.forwardedFrom,
  });

  /// The same message with [media] replaced (copyWith can't clear or swap it by design).
  static GroupMessage withMedia(GroupMessage m, ChatMedia? media) => GroupMessage(
        id: m.id,
        groupId: m.groupId,
        userId: m.userId,
        userName: m.userName,
        userAvatar: m.userAvatar,
        message: m.message,
        msgType: media != null && m.msgType == 'text' ? media.kind : m.msgType,
        imageUrl: m.imageUrl,
        localImagePath: m.localImagePath,
        poll: m.poll,
        createdAt: m.createdAt,
        pending: m.pending,
        edited: m.edited,
        replyTo: m.replyTo,
        reactions: m.reactions,
        media: media,
        forwardedFrom: m.forwardedFrom,
      );

  GroupMessage copyWith({
    String? message,
    GroupPoll? poll,
    bool? edited,
    MessageReply? replyTo,
    List<MessageReaction>? reactions,
  }) =>
      GroupMessage(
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
        reactions: reactions ?? this.reactions,
        media: media,
        forwardedFrom: forwardedFrom,
      );

  factory GroupMessage.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawGroupId = json['group_id'];
    final parsedDate = DateTime.tryParse((json['created_at'] ?? '').toString());
    final rawImg = (json['image_url'] ?? '').toString().trim();
    final rawAv = (json['user_avatar'] ?? '').toString().trim();
    final rawPoll = json['poll'];
    final media = ChatMedia.tryParse(json['media']);
    final type = (json['msg_type'] ?? 'text').toString();
    return GroupMessage(
      id: rawId is num ? rawId.toInt() : int.tryParse(rawId.toString()) ?? 0,
      groupId: rawGroupId is num ? rawGroupId.toInt() : int.tryParse(rawGroupId.toString()) ?? 0,
      userId: (json['user_id'] ?? json['sender_id'] ?? '').toString(),
      userName: ((json['user_name'] ?? '').toString().trim().isEmpty) ? 'Student' : json['user_name'].toString(),
      userAvatar: rawAv.isEmpty ? null : rawAv,
      message: (json['message'] ?? '').toString(),
      msgType: (media != null && type == 'text') ? media.kind : type,
      imageUrl: rawImg.isEmpty ? null : rawImg,
      media: media,
      poll: rawPoll is Map ? GroupPoll.fromJson(Map<String, dynamic>.from(rawPoll)) : null,
      edited: json['edited'] == true || json['edited'] == 1,
      replyTo: MessageReply.tryParse(json['reply_to']),
      forwardedFrom:
          (json['forwarded_from'] ?? '').toString().trim().isEmpty ? null : json['forwarded_from'].toString(),
      createdAt: (parsedDate ?? DateTime.now()).toLocal(),
    );
  }

  /// Parses a realtime FCM data payload into a GroupMessage, or returns null if invalid.
  static GroupMessage? fromFcmData(Map<String, dynamic> data) {
    if (data['type'] != 'group_chat') return null;
    final msgType = (data['msg_type'] ?? 'text').toString();
    // Polls/quizzes and videos/files carry structured data in MySQL, so the caller syncs via after_id.
    if (msgType == 'poll' || msgType == 'quiz' || msgType == 'video' || msgType == 'file') return null;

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
    final msgType = (data['msg_type'] ?? 'text').toString();
    if (type == 'direct_chat' && (msgType == 'video' || msgType == 'file')) return null; // synced via after_id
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
        var next = (m.replyTo == null && prev?.replyTo != null) ? m.copyWith(replyTo: prev!.replyTo) : m;
        // Reactions arrive separately (applyReactions), so message updates keep the current ones.
        if (prev != null && next.reactions.isEmpty && prev.reactions.isNotEmpty) {
          next = next.copyWith(reactions: prev.reactions);
        }
        // An edit push carries only the caption; keep the attachment.
        if (prev?.media != null && next.media == null) {
          next = GroupMessage.withMedia(next, prev!.media);
        }
        byId[m.id] = next;
      }
    }

    final confirmed = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    return [...confirmed, ...pendingList];
  }

  /// Applies the server's reactions for every message with id >= [fromId] (the synced window):
  /// listed messages get their reactions, the rest have none.
  static List<GroupMessage> applyReactions(
    List<GroupMessage> messages,
    Map<int, List<MessageReaction>> byId, {
    required int fromId,
  }) {
    if (fromId <= 0) return messages;
    var changed = false;
    final next = messages.map((m) {
      if (m.pending || m.id < fromId) return m;
      final r = byId[m.id] ?? const <MessageReaction>[];
      if (_sameReactions(m.reactions, r)) return m;
      changed = true;
      return m.copyWith(reactions: r);
    }).toList();
    return changed ? next : messages;
  }

  static bool _sameReactions(List<MessageReaction> a, List<MessageReaction> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].emoji != b[i].emoji || a[i].count != b[i].count || a[i].mine != b[i].mine) return false;
    }
    return true;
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
