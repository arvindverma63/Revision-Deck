import 'package:cloud_firestore/cloud_firestore.dart';

class ChatService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<void> sendMessage({
    required String groupId,
    required String userId,
    required String userName,
    required String message,
  }) async {
    await _db
        .collection('groups')
        .doc(groupId)
        .collection('messages')
        .add({
      'userId': userId,
      'userName': userName,
      'message': message,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot> getMessages(String groupId) {
    return _db
        .collection('groups')
        .doc(groupId)
        .collection('messages')
        .orderBy('timestamp')
        .snapshots();
  }

  Future<String> createGroupChat(String groupName) async {
    final doc = await _db.collection('groups').add({
      'name': groupName,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }
}
