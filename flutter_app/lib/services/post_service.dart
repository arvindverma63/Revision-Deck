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

  Future<PostFeedPage> feed({
    String? exam,
    String? category,
    String? tag,
    bool mine = false,
    String? userId,
    int? beforeId,
    String? query,
    bool withImages = false,
    bool top = false,
    int? offset,
  }) async {
    final res = await api.get('/posts/feed', params: {
      if (exam != null && exam.isNotEmpty) 'exam': exam,
      if (category != null && category.isNotEmpty) 'category': category,
      if (tag != null && tag.isNotEmpty) 'tag': tag,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      if (withImages) 'has_image': 1,
      if (top) 'sort': 'top',
      if (top && offset != null && offset > 0) 'offset': offset,
      if (mine) 'mine': 1,
      if (userId != null && userId.isNotEmpty) 'user_id': userId,
      if (beforeId != null && beforeId > 0) 'before_id': beforeId,
    });
    final d = _data(res);
    final posts = ((d['posts'] as List?) ?? const [])
        .map((e) => PostModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return PostFeedPage(posts, d['has_more'] == true, int.tryParse('${d['before_id'] ?? ''}'),
        int.tryParse('${d['next_offset'] ?? ''}'));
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

  Future<(PostComment, int)> comment(int postId, String body, {int? parentId, String? imageUrl}) async {
    final d = _data(await api.post('/posts/comment', {
      'post_id': postId,
      'body': body,
      if (parentId != null) 'parent_id': parentId,
      if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
    }));
    return (
      PostComment.fromJson(Map<String, dynamic>.from(d['comment'] as Map)),
      int.tryParse('${d['comment_count'] ?? 0}') ?? 0,
    );
  }

  Future<(bool, int)> setCommentLiked(int commentId, bool liked) async {
    final d = _data(await api.post('/posts/comment-like', {'comment_id': commentId, 'liked': liked}));
    return (d['liked'] == true, int.tryParse('${d['like_count'] ?? 0}') ?? 0);
  }

  /// Trending hashtags from the last 30 days (optionally for one exam).
  Future<List<TrendingTag>> trendingTags({String? exam}) async {
    final d = _data(await api.get('/posts/tags', params: {if (exam != null && exam.isNotEmpty) 'exam': exam}));
    return ((d['tags'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .map((m) => TrendingTag((m['tag'] ?? '').toString(), int.tryParse('${m['count'] ?? 0}') ?? 0))
        .where((t) => t.tag.isNotEmpty)
        .toList();
  }

  Future<void> deletePost(int postId) async {
    await api.post('/posts/delete', {'post_id': postId});
    changed.value++;
  }

  Future<void> deleteComment(int commentId) => api.post('/posts/delete', {'comment_id': commentId});

  Future<void> report({required int postId, int? commentId, required String reason}) =>
      api.post('/posts/report', {'post_id': postId, if (commentId != null) 'comment_id': commentId, 'reason': reason});
}
