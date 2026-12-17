import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../models/group_message_model.dart';
import '../models/group_model.dart';
import '../models/social_models.dart';
import '../models/user_model.dart';
import 'api_service.dart';
import '../widgets/chat_typing.dart' show parseTyping;

typedef PartnerContact = ({
  UserModel user,
  bool hasStory,
  String matchStatus,
  String matchDirection,
  String? lastMessage,
  DateTime? lastAt,
  bool lastFromMe,
  bool hasDm,
  bool isMuted,
  int unread,
  ChatPresence? presence,
  MessageStatus? lastStatus,
});

typedef PartnerSearchResult = ({
  UserModel user,
  int score,
  bool sameField,
  String matchStatus,
  String matchDirection,
});

class ChatService {
  static String topicForGroup(int groupId) => 'group_$groupId';

  Future<
      ({
        List<GroupMessage> messages,
        List<GroupPoll> polls,
        bool fcmEnabled,
        Map<int, List<MessageReaction>> reactions,
        int reactionsFromId,
        ChatReceipts? receipts,
        int onlineCount,
        List<GroupMessage> editedMessages,
        List<int> activeIds,
        List<({String id, String name})> typing,
        List<String> onlineNames,
      })> fetchMessages(
    ApiService api,
    int groupId, {
    int afterId = 0,
    List<int> pollIds = const [],
  }) async {
    final res = await api.get('/groups/messages', params: {
      'group_id': groupId,
      if (afterId > 0) 'after_id': afterId,
      if (pollIds.isNotEmpty) 'poll_ids': pollIds.join(','),
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    final raw = (data['messages'] as List?) ?? const [];
    final rawPolls = (data['polls'] as List?) ?? const [];
    return (
      messages: raw.map((j) => GroupMessage.fromJson(Map<String, dynamic>.from(j as Map))).toList(),
      polls: rawPolls.map((j) => GroupPoll.fromJson(Map<String, dynamic>.from(j as Map))).toList(),
      fcmEnabled: data['fcm_enabled'] == true,
      reactions: MessageReaction.mapFrom(data['reactions']),
      reactionsFromId: int.tryParse('${data['reactions_from_id'] ?? 0}') ?? 0,
      receipts: ChatReceipts.tryParse(data['receipts']),
      onlineCount: int.tryParse('${data['online_count'] ?? 0}') ?? 0,
      editedMessages: ((data['edited_messages'] as List?) ?? const [])
          .map((j) => GroupMessage.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList(),
      activeIds: ((data['active_ids'] as List?) ?? const [])
          .map((e) => e is num ? e.toInt() : int.tryParse('$e') ?? 0)
          .where((id) => id > 0)
          .toList(),
      typing: parseTyping(data['typing']),
      onlineNames: ((data['online_names'] as List?) ?? const []).map((e) => '$e').toList(),
    );
  }

  Future<GroupMessage> editGroupMessage(ApiService api, {required int messageId, required String message}) async {
    final res = await api.post('/groups/edit', {'message_id': messageId, 'message': message});
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupMessage.fromJson(Map<String, dynamic>.from(data['message'] as Map));
  }

  Future<void> deleteGroupMessage(ApiService api, {required int messageId, required bool forEveryone}) async {
    await api.post('/groups/delete', {'message_id': messageId, 'for_everyone': forEveryone});
  }

  /// Deletes several messages of one group at once (multi-select).
  Future<void> deleteGroupMessages(ApiService api, {required List<int> ids, required bool forEveryone}) async {
    await api.post('/groups/delete', {'message_ids': ids, 'for_everyone': forEveryone});
  }

  /// Deletes several partner-chat messages at once (multi-select).
  Future<void> deleteDmMessages(ApiService api, {required List<int> ids, required bool forEveryone}) async {
    await api.post('/dm/delete', {'message_ids': ids, 'for_everyone': forEveryone});
  }

  /// Forwards messages ([groupIds] from group chats, [dmIds] from partner chats) to groups and
  /// partners. Returns the server's confirmation text, e.g. "Forwarded 3 messages to 2 chats".
  Future<String> forwardMessages(
    ApiService api, {
    List<int> groupIds = const [],
    List<int> dmIds = const [],
    List<int> toGroups = const [],
    List<String> toPeers = const [],
  }) async {
    final res = await api.post('/chat/forward', {
      'items': [
        for (final id in groupIds) {'source': 'group', 'id': id},
        for (final id in dmIds) {'source': 'dm', 'id': id},
      ],
      'targets': [
        for (final id in toGroups) {'type': 'group', 'id': id},
        for (final id in toPeers) {'type': 'dm', 'id': id},
      ],
    });
    return (res.data['message'] ?? 'Forwarded').toString();
  }

  /// Sets, changes or (same emoji again / empty) removes my reaction. Returns the message's reactions.
  Future<List<MessageReaction>> react(
    ApiService api, {
    required bool isDm,
    required int messageId,
    required String emoji,
  }) async {
    final res = await api.post('/chat/react', {
      'kind': isDm ? 'dm' : 'group',
      'message_id': messageId,
      'emoji': emoji,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return MessageReaction.listFrom(data['reactions']);
  }

  /// Who has read / received one of my group messages.
  Future<
      ({
        List<({String id, String name, String? avatarUrl, DateTime? at})> read,
        List<({String id, String name, String? avatarUrl, DateTime? at})> delivered,
        List<({String id, String name, String? avatarUrl, DateTime? at})> pending,
      })> groupMessageInfo(ApiService api, int messageId) async {
    final res = await api.get('/groups/message-info', params: {'message_id': messageId});
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    List<({String id, String name, String? avatarUrl, DateTime? at})> people(Object? raw) => [
          if (raw is List)
            for (final p in raw)
              if (p is Map)
                (
                  id: (p['id'] ?? '').toString(),
                  name: (p['name'] ?? 'Student').toString(),
                  avatarUrl: (p['avatar_url'] ?? '').toString().isEmpty ? null : p['avatar_url'].toString(),
                  at: DateTime.tryParse('${p['at'] ?? ''}')?.toLocal(),
                ),
        ];
    return (read: people(data['read']), delivered: people(data['delivered']), pending: people(data['pending']));
  }

  Future<String> uploadImage(
    ApiService api, {
    required int groupId,
    required String filePath,
  }) async {
    final form = FormData.fromMap({
      'group_id': groupId,
      'image': await MultipartFile.fromFile(filePath),
    });
    final res = await api.postMultipart('/groups/upload-image', form);
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return (data['url'] ?? '').toString();
  }

  Future<GroupMessage> sendMessage(
    ApiService api, {
    required int groupId,
    required String userName,
    String message = '',
    String? imageUrl,
    int? replyToId,
    int? mediaId,
  }) async {
    final res = await api.post('/groups/send', {
      'group_id': groupId,
      'user_name': userName,
      'message': message,
      if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
      if (mediaId != null && mediaId > 0) 'media_id': mediaId,
      if (replyToId != null && replyToId > 0) 'reply_to_id': replyToId,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupMessage.fromJson(Map<String, dynamic>.from(data['message'] as Map));
  }

  Future<GroupMessage> createPoll(
    ApiService api, {
    required int groupId,
    required String userName,
    required String question,
    required String pollType, // 'poll' | 'quiz'
    required List<String> options,
    bool allowsMultiple = false,
    int? correctOption,
    String? explanation,
  }) async {
    final res = await api.post('/groups/poll-create', {
      'group_id': groupId,
      'user_name': userName,
      'question': question,
      'poll_type': pollType,
      'options': options,
      'allows_multiple': allowsMultiple,
      if (correctOption != null) 'correct_option': correctOption,
      if (explanation != null && explanation.trim().isNotEmpty) 'explanation': explanation.trim(),
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupMessage.fromJson(Map<String, dynamic>.from(data['message'] as Map));
  }

  Future<GroupPoll> votePoll(
    ApiService api, {
    required int pollId,
    required int optIndex,
  }) async {
    final res = await api.post('/groups/poll-vote', {
      'poll_id': pollId,
      'opt_index': optIndex,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupPoll.fromJson(Map<String, dynamic>.from(data['poll'] as Map));
  }

  Future<GroupPoll> fetchPoll(ApiService api, int pollId) async {
    final res = await api.get('/groups/poll', params: {'poll_id': pollId});
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupPoll.fromJson(Map<String, dynamic>.from(data['poll'] as Map));
  }

  Future<List<GeneratedQuizDraft>> generateQuizzes(
    ApiService api, {
    required int groupId,
    required String topic,
    String? exam,
    String? notes,
    int count = 1,
  }) async {
    final res = await api.post('/groups/poll-generate', {
      'group_id': groupId,
      'topic': topic,
      if (exam != null && exam.isNotEmpty) 'exam': exam,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      'count': count,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    final raw = (data['quizzes'] as List?) ?? const [];
    return raw.map((j) => GeneratedQuizDraft.fromJson(Map<String, dynamic>.from(j as Map))).toList();
  }

  Future<GroupInfoData> fetchGroupInfo(ApiService api, int groupId) async {
    final res = await api.get('/groups/info', params: {'group_id': groupId});
    return GroupInfoData.fromJson(Map<String, dynamic>.from(res.data['data'] as Map));
  }

  Future<UserProfileData> fetchUserProfile(ApiService api, String userId) async {
    final res = await api.get('/users/profile', params: {'user_id': userId});
    return UserProfileData.fromJson(Map<String, dynamic>.from(res.data['data'] as Map));
  }

  Future<String> uploadAvatar(ApiService api, String filePath) async {
    final form = FormData.fromMap({'image': await MultipartFile.fromFile(filePath)});
    final res = await api.postMultipart('/users/avatar', form);
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return (data['avatar_url'] ?? '').toString();
  }

  Future<List<StoryGroup>> fetchStories(ApiService api) async {
    final res = await api.get('/stories/list');
    final raw = (res.data['data'] as List?) ?? const [];
    return raw.map((j) => StoryGroup.fromJson(Map<String, dynamic>.from(j as Map))).toList();
  }

  Future<UserStory> createStory(ApiService api, {required String filePath, String? caption}) async {
    final form = FormData.fromMap({
      'image': await MultipartFile.fromFile(filePath),
      if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
    });
    final res = await api.postMultipart('/stories/create', form);
    return UserStory.fromJson(Map<String, dynamic>.from(res.data['data'] as Map));
  }

  Future<void> markStoryViewed(ApiService api, int storyId) async {
    try {
      await api.post('/stories/view', {'story_id': storyId});
    } catch (_) {}
  }

  Future<void> deleteStory(ApiService api, int storyId) async {
    await api.post('/stories/delete', {'story_id': storyId});
  }

  Future<String> uploadGroupAvatar(ApiService api, {required int groupId, required String filePath}) async {
    final form = FormData.fromMap({
      'group_id': groupId,
      'image': await MultipartFile.fromFile(filePath),
    });
    final res = await api.postMultipart('/groups/avatar', form);
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return (data['avatar_url'] ?? '').toString();
  }

  Future<List<GroupMemberInfo>> searchUsersForGroup(ApiService api, int groupId, {String query = ''}) async {
    final res = await api.get('/groups/search-users', params: {
      'group_id': groupId,
      if (query.trim().isNotEmpty) 'q': query.trim(),
    });
    final raw = (res.data['data'] as List?) ?? const [];
    return raw.map((j) => GroupMemberInfo.fromJson(Map<String, dynamic>.from(j as Map))).toList();
  }

  Future<GroupMemberInfo> addGroupMember(ApiService api, {required int groupId, required String userId}) async {
    final res = await api.post('/groups/add-member', {
      'group_id': groupId,
      'user_id': userId,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupMemberInfo.fromJson(Map<String, dynamic>.from(data['member'] as Map));
  }

  Future<({String inviteCode, String inviteLink})> resetGroupInvite(ApiService api, int groupId) async {
    final res = await api.post('/groups/invite-reset', {'group_id': groupId});
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return (
      inviteCode: (data['invite_code'] ?? '').toString(),
      inviteLink: (data['invite_link'] ?? '').toString(),
    );
  }

  Future<GroupModel> joinByInvite(ApiService api, String codeOrLink) async {
    final res = await api.post('/groups/join', {'invite_code': codeOrLink});
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupModel.fromJson(Map<String, dynamic>.from(data['group'] as Map));
  }

  Future<void> subscribeToGroup(int groupId) async {
    if (kIsWeb) return;
    try {
      await FirebaseMessaging.instance.subscribeToTopic(topicForGroup(groupId));
    } catch (_) {
      // Realtime push is an optimization; MySQL sync still works if FCM topic subscription fails.
    }
  }

  /// Emits FCM data payloads for this group (chat message, poll creation notice, or poll vote).
  Stream<Map<String, dynamic>> realtimeEvents(int groupId) {
    if (kIsWeb) return const Stream.empty();
    return FirebaseMessaging.onMessage.map((m) => m.data).where((d) =>
        const {
          'group_chat',
          'group_poll_vote',
          'group_receipt',
          'chat_reaction',
          'group_chat_edit',
          'group_chat_delete',
          'chat_typing'
        }.contains(d['type']) &&
        d['group_id']?.toString() == '$groupId');
  }

  static String topicForDm(String uidA, String uidB) {
    final cleanA = uidA.replaceAll(RegExp(r'[^A-Za-z0-9_.~-]'), '');
    final cleanB = uidB.replaceAll(RegExp(r'[^A-Za-z0-9_.~-]'), '');
    final pair = [cleanA, cleanB]..sort();
    return 'dm_${pair[0]}_${pair[1]}';
  }

  Future<String> respondToMatch(ApiService api, {required String userId, required String action}) async {
    final res = await api.post('/match/respond', {'user_id': userId, 'action': action});
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return (data['status'] ?? action).toString();
  }

  Future<String> requestMatch(ApiService api, String matchedUserId) async {
    final res = await api.post('/match/request', {'matched_user_id': matchedUserId});
    final data = res.data['data'];
    return data is Map ? (data['status'] ?? 'pending').toString() : 'pending';
  }

  Future<({List<PartnerContact> incoming, List<PartnerContact> contacts})> fetchPartnerContacts(ApiService api) async {
    final res = await api.get('/match/partners');
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    List<PartnerContact> parseList(String key) {
      final raw = (data[key] as List?) ?? const [];
      return raw.map((j) {
        final m = Map<String, dynamic>.from(j as Map);
        final lastAtStr = (m['last_at'] ?? '').toString();
        return (
          user: UserModel.fromJson(Map<String, dynamic>.from(m['user'] as Map)),
          hasStory: m['has_story'] == true,
          matchStatus: (m['match_status'] ?? '').toString(),
          matchDirection: (m['match_direction'] ?? '').toString(),
          lastMessage: m['last_message']?.toString(),
          lastAt: lastAtStr.isEmpty ? null : DateTime.tryParse(lastAtStr)?.toLocal(),
          lastFromMe: m['last_from_me'] == true,
          hasDm: m['has_dm'] == true,
          isMuted: m['is_muted'] == true || m['is_muted'] == 1,
          unread: int.tryParse('${m['unread'] ?? 0}') ?? 0,
          presence: ChatPresence.tryParse(m['presence']),
          lastStatus: switch (m['last_status']) {
            'read' => MessageStatus.read,
            'delivered' => MessageStatus.delivered,
            'sent' => MessageStatus.sent,
            _ => null,
          },
        );
      }).toList();
    }

    return (incoming: parseList('incoming'), contacts: parseList('contacts'));
  }

  Future<List<PartnerSearchResult>> searchPublicPartners(ApiService api, {String query = ''}) async {
    final res = await api.get('/match/search', params: {
      if (query.trim().isNotEmpty) 'q': query.trim(),
    });
    final raw = (res.data['data'] as List?) ?? const [];
    return raw.map((j) {
      final m = Map<String, dynamic>.from(j as Map);
      return (
        user: UserModel.fromJson(Map<String, dynamic>.from(m['user'] as Map)),
        score: (m['score'] as num?)?.toInt() ?? 0,
        sameField: m['same_field'] == true,
        matchStatus: (m['match_status'] ?? '').toString(),
        matchDirection: (m['match_direction'] ?? '').toString(),
      );
    }).toList();
  }

  Future<List<({UserModel user, String lastMessage, DateTime lastAt, bool lastFromMe})>> fetchDmThreads(
      ApiService api) async {
    final res = await api.get('/dm/threads');
    final raw = (res.data['data'] as List?) ?? const [];
    return raw.map((j) {
      final m = Map<String, dynamic>.from(j as Map);
      return (
        user: UserModel.fromJson(Map<String, dynamic>.from(m['user'] as Map)),
        lastMessage: (m['last_message'] ?? '').toString(),
        lastAt: (DateTime.tryParse((m['last_at'] ?? '').toString()) ?? DateTime.now()).toLocal(),
        lastFromMe: m['last_from_me'] == true,
      );
    }).toList();
  }

  Future<
      ({
        List<GroupMessage> messages,
        List<GroupMessage> editedMessages,
        List<int> activeIds,
        bool isMuted,
        bool fcmEnabled,
        Map<int, List<MessageReaction>> reactions,
        ChatReceipts? receipts,
        ChatPresence? presence,
        bool peerTyping,
      })> fetchDmMessages(
    ApiService api,
    String peerId, {
    int afterId = 0,
  }) async {
    final res = await api.get('/dm/messages', params: {
      'peer_id': peerId,
      if (afterId > 0) 'after_id': afterId,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    final raw = (data['messages'] as List?) ?? const [];
    final rawEdited = (data['edited_messages'] as List?) ?? const [];
    final rawIds = (data['active_ids'] as List?) ?? const [];
    return (
      messages: raw.map((j) => GroupMessage.fromJson(Map<String, dynamic>.from(j as Map))).toList(),
      editedMessages: rawEdited.map((j) => GroupMessage.fromJson(Map<String, dynamic>.from(j as Map))).toList(),
      activeIds:
          rawIds.map((e) => e is num ? e.toInt() : int.tryParse(e.toString()) ?? 0).where((id) => id > 0).toList(),
      isMuted: data['is_muted'] == true || data['is_muted'] == 1,
      fcmEnabled: data['fcm_enabled'] == true,
      reactions: MessageReaction.mapFrom(data['reactions']),
      receipts: ChatReceipts.tryParse(data['receipts']),
      presence: ChatPresence.tryParse(data['presence']),
      peerTyping: data['typing'] == true,
    );
  }

  Future<GroupMessage> editDmMessage(
    ApiService api, {
    required int messageId,
    required String message,
  }) async {
    final res = await api.post('/dm/edit', {
      'message_id': messageId,
      'message': message,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupMessage.fromJson(Map<String, dynamic>.from(data['message'] as Map));
  }

  Future<void> deleteDmMessage(
    ApiService api, {
    required int messageId,
    required bool forEveryone,
  }) async {
    await api.post('/dm/delete', {
      'message_id': messageId,
      'for_everyone': forEveryone,
    });
  }

  Future<void> clearDmHistory(ApiService api, {required String peerId}) async {
    await api.post('/dm/delete', {
      'clear_all': true,
      'peer_id': peerId,
    });
  }

  Future<bool> setDmMuted(ApiService api, {required String peerId, required bool muted}) async {
    final res = await api.post('/dm/mute', {
      'peer_id': peerId,
      'muted': muted,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return data['muted'] == true || data['muted'] == 1;
  }

  /// Uploads a video or file for a chat (kept on the server for 2 days). Send it with mediaId.
  Future<ChatMedia> uploadChatMedia(
    ApiService api, {
    required String filePath,
    required String kind,
    required String name,
    int? durationMs,
    int? width,
    int? height,
    String? thumbBase64,
    ProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    final form = FormData.fromMap({
      'kind': kind,
      'name': name,
      if (durationMs != null) 'duration_ms': durationMs,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (thumbBase64 != null) 'thumb': thumbBase64,
      'file': await MultipartFile.fromFile(filePath, filename: name),
    });
    final res = await api.postMultipart('/chat/upload', form, onSendProgress: onProgress, cancelToken: cancelToken);
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    final media = ChatMedia.tryParse(data['media']);
    if (media == null) throw StateError('Upload failed');
    return media;
  }

  Future<String> uploadDmImage(ApiService api, {required String filePath}) async {
    final form = FormData.fromMap({'image': await MultipartFile.fromFile(filePath)});
    final res = await api.postMultipart('/dm/upload-image', form);
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return (data['url'] ?? '').toString();
  }

  Future<GroupMessage> sendDmMessage(
    ApiService api, {
    required String peerId,
    required String userName,
    String message = '',
    String? imageUrl,
    int? replyToId,
    int? mediaId,
  }) async {
    final res = await api.post('/dm/send', {
      'peer_id': peerId,
      'user_name': userName,
      'message': message,
      if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
      if (mediaId != null && mediaId > 0) 'media_id': mediaId,
      if (replyToId != null && replyToId > 0) 'reply_to_id': replyToId,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupMessage.fromJson(Map<String, dynamic>.from(data['message'] as Map));
  }

  Future<void> subscribeToDm(String myUid, String peerUid) async {
    if (kIsWeb) return;
    try {
      await FirebaseMessaging.instance.subscribeToTopic(topicForDm(myUid, peerUid));
    } catch (_) {}
  }

  Stream<Map<String, dynamic>> dmRealtimeEvents(String myUid, String peerUid) {
    if (kIsWeb) return const Stream.empty();
    final topic = topicForDm(myUid, peerUid);
    return FirebaseMessaging.onMessage.map((m) => m.data).where((d) {
      final type = d['type']?.toString();
      final isDmEvent = const {
        'direct_chat',
        'direct_chat_edit',
        'direct_chat_delete',
        'direct_chat_receipt',
        'chat_reaction',
        'chat_typing',
      }.contains(type);
      return isDmEvent && d['dm_topic']?.toString() == topic;
    });
  }
}
