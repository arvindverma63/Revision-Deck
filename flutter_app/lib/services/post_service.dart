import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/post_model.dart';
import 'api_service.dart';

/// Threads feed API (/api/posts/*).
class PostService {
  final ApiService api;
  PostService(this.api);

  /// Bumped when a post is created or deleted elsewhere so the feed can reload.
  static final ValueNotifier<int> changed = ValueNotifier<int>(0);

  Map<String, dynamic> _data(Response res) => Map<String, dynamic>.from(res.data['data'] as Map);

  Future<PostFeedPage> feed({String? exam, String? category, bool mine = false, String? userId, int? beforeId}) async {
    final res = await api.get('/posts/feed', params: {
      if (exam != null && exam.isNotEmpty) 'exam': exam,
      if (category != null && category.isNotEmpty) 'category': category,
      if (mine) 'mine': 1,
      if (userId != null && userId.isNotEmpty) 'user_id': userId,
      if (beforeId != null && beforeId > 0) 'before_id': beforeId,
    });
    final d = _data(res);
    final posts = ((d['posts'] as List?) ?? const [])
        .map((e) => PostModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return PostFeedPage(posts, d['has_more'] == true, int.tryParse('${d['before_id'] ?? ''}'));
  }

  Future<(PostModel, List<PostComment>)> get(int postId) async {
    final d = _data(await api.get('/posts/get', params: {'id': postId}));
    final post = PostModel.fromJson(Map<String, dynamic>.from(d['post'] as Map));
    final comments = ((d['comments'] as List?) ?? const [])
        .map((e) => PostComment.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return (post, comments);
  }

  Future<PostModel> create({required String body, required String category, String exam = '', String? imageUrl}) async {
    final d = _data(await api.post('/posts/create', {
      'body': body,
      'category': category,
      'exam': exam,
      if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
    }));
    changed.value++;
    return PostModel.fromJson(Map<String, dynamic>.from(d['post'] as Map));
  }

  Future<String> uploadImage(String filePath) async {
    final form = FormData.fromMap({'image': await MultipartFile.fromFile(filePath)});
    final res = await api.postMultipart('/posts/upload-image', form);
    return (_data(res)['url'] ?? '').toString();
  }

  Future<(bool, int)> setLiked(int postId, bool liked) async {
    final d = _data(await api.post('/posts/like', {'post_id': postId, 'liked': liked}));
    return (d['liked'] == true, int.tryParse('${d['like_count'] ?? 0}') ?? 0);
  }

  Future<(PostComment, int)> comment(int postId, String body) async {
    final d = _data(await api.post('/posts/comment', {'post_id': postId, 'body': body}));
    return (
      PostComment.fromJson(Map<String, dynamic>.from(d['comment'] as Map)),
      int.tryParse('${d['comment_count'] ?? 0}') ?? 0,
    );
  }

  Future<void> deletePost(int postId) async {
    await api.post('/posts/delete', {'post_id': postId});
    changed.value++;
  }

  Future<void> deleteComment(int commentId) => api.post('/posts/delete', {'comment_id': commentId});

  Future<void> report({required int postId, int? commentId, required String reason}) =>
      api.post('/posts/report', {'post_id': postId, if (commentId != null) 'comment_id': commentId, 'reason': reason});
}
