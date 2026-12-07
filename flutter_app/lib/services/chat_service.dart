import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../models/group_message_model.dart';
import 'api_service.dart';

class ChatService {
  static String topicForGroup(int groupId) => 'group_$groupId';

  Future<({List<GroupMessage> messages, bool fcmEnabled})> fetchMessages(
    ApiService api,
    int groupId, {
    int afterId = 0,
  }) async {
    final res = await api.get('/groups/messages', params: {
      'group_id': groupId,
      if (afterId > 0) 'after_id': afterId,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    final raw = (data['messages'] as List?) ?? const [];
    final messages = raw
        .map((j) => GroupMessage.fromJson(Map<String, dynamic>.from(j as Map)))
        .toList();
    return (
      messages: messages,
      fcmEnabled: data['fcm_enabled'] == true,
    );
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
  }) async {
    final res = await api.post('/groups/send', {
      'group_id': groupId,
      'user_name': userName,
      'message': message,
      if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
    });
    final data = Map<String, dynamic>.from(res.data['data'] as Map);
    return GroupMessage.fromJson(Map<String, dynamic>.from(data['message'] as Map));
  }

  Future<void> subscribeToGroup(int groupId) async {
    if (kIsWeb) return;
    try {
      await FirebaseMessaging.instance.subscribeToTopic(topicForGroup(groupId));
    } catch (_) {
      // Realtime push is an optimization; MySQL sync still works if FCM topic subscription fails.
    }
  }

  Stream<GroupMessage> realtimeStream(int groupId) {
    if (kIsWeb) return const Stream.empty();
    return FirebaseMessaging.onMessage
        .map((m) => GroupMessage.fromFcmData(m.data))
        .where((m) => m != null && m.groupId == groupId)
        .cast<GroupMessage>();
  }
}
