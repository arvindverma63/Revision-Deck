import 'package:flutter/material.dart';

/// Topic of a Threads post. `id` matches the backend's POST_CATEGORIES.
class PostCategory {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const PostCategory(this.id, this.label, this.icon, this.color);
}

const kPostCategories = <PostCategory>[
  PostCategory('general', 'General', Icons.chat_bubble_outline, Color(0xFF3390EC)),
  PostCategory('exam', 'Exam news', Icons.campaign_outlined, Color(0xFFE67E22)),
  PostCategory('result', 'Results', Icons.emoji_events_outlined, Color(0xFF2EA44F)),
  PostCategory('doubt', 'Doubts', Icons.help_outline, Color(0xFF8E44AD)),
  PostCategory('resource', 'Resources', Icons.menu_book_outlined, Color(0xFF16A2B8)),
  PostCategory('motivation', 'Motivation', Icons.local_fire_department_outlined, Color(0xFFE74C3C)),
];

PostCategory postCategory(String id) =>
    kPostCategories.firstWhere((c) => c.id == id, orElse: () => kPostCategories.first);

DateTime _parseTime(Object? v) => (DateTime.tryParse('${v ?? ''}') ?? DateTime.now()).toLocal();

class PostModel {
  final int id;
  final String userId;
  final String userName;
  final String? userAvatar;
  final String exam;
  final String category;
  final String body;
  final String? imageUrl;
  final int likeCount;
  final int commentCount;
  final bool liked;
  final bool isMine;
  final DateTime createdAt;
  final bool userIsPro;
  final bool isBoosted;

  const PostModel({
    required this.id,
    required this.userId,
    required this.userName,
    this.userAvatar,
    this.exam = '',
    this.category = 'general',
    required this.body,
    this.imageUrl,
    this.likeCount = 0,
    this.commentCount = 0,
    this.liked = false,
    this.isMine = false,
    required this.createdAt,
    this.userIsPro = false,
    this.isBoosted = false,
  });

  factory PostModel.fromJson(Map<String, dynamic> j) {
    final img = (j['image_url'] ?? '').toString().trim();
    final av = (j['user_avatar'] ?? '').toString().trim();
    final name = (j['user_name'] ?? '').toString().trim();
    return PostModel(
      id: int.tryParse('${j['id']}') ?? 0,
      userId: (j['user_id'] ?? '').toString(),
      userName: name.isEmpty ? 'Student' : name,
      userAvatar: av.isEmpty ? null : av,
      exam: (j['exam'] ?? '').toString(),
      category: (j['category'] ?? 'general').toString(),
      body: (j['body'] ?? '').toString(),
      imageUrl: img.isEmpty ? null : img,
      likeCount: int.tryParse('${j['like_count'] ?? 0}') ?? 0,
      commentCount: int.tryParse('${j['comment_count'] ?? 0}') ?? 0,
      liked: j['liked'] == true || j['liked'] == 1 || j['liked'] == '1',
      isMine: j['is_mine'] == true,
      createdAt: _parseTime(j['created_at']),
      userIsPro: j['user_is_pro'] == true,
      isBoosted: j['is_boosted'] == true,
    );
  }

  PostModel copyWith({bool? liked, int? likeCount, int? commentCount, bool? isBoosted}) => PostModel(
        id: id,
        userId: userId,
        userName: userName,
        userAvatar: userAvatar,
        exam: exam,
        category: category,
        body: body,
        imageUrl: imageUrl,
        likeCount: likeCount ?? this.likeCount,
        commentCount: commentCount ?? this.commentCount,
        liked: liked ?? this.liked,
        isMine: isMine,
        createdAt: createdAt,
        userIsPro: userIsPro,
        isBoosted: isBoosted ?? this.isBoosted,
      );
}

class PostComment {
  final int id;
  final int postId;
  final int? parentId; // top-level comment this replies to (one level deep)
  final String userId;
  final String userName;
  final String? userAvatar;
  final String body;
  final String? imageUrl;
  final String? localImagePath; // while sending
  final int likeCount;
  final bool liked;
  final bool isMine;
  final bool isAuthor;
  final bool canDelete;
  final DateTime createdAt;
  final bool pending;
  final bool userIsPro;

  const PostComment({
    required this.id,
    required this.postId,
    this.parentId,
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.body,
    this.imageUrl,
    this.localImagePath,
    this.likeCount = 0,
    this.liked = false,
    this.isMine = false,
    this.isAuthor = false,
    this.canDelete = false,
    required this.createdAt,
    this.pending = false,
    this.userIsPro = false,
  });

  factory PostComment.fromJson(Map<String, dynamic> j) {
    final av = (j['user_avatar'] ?? '').toString().trim();
    final name = (j['user_name'] ?? '').toString().trim();
    final img = (j['image_url'] ?? '').toString().trim();
    final parent = int.tryParse('${j['parent_id'] ?? ''}');
    return PostComment(
      id: int.tryParse('${j['id']}') ?? 0,
      postId: int.tryParse('${j['post_id']}') ?? 0,
      parentId: parent != null && parent > 0 ? parent : null,
      userId: (j['user_id'] ?? '').toString(),
      userName: name.isEmpty ? 'Student' : name,
      userAvatar: av.isEmpty ? null : av,
      body: (j['body'] ?? '').toString(),
      imageUrl: img.isEmpty ? null : img,
      likeCount: int.tryParse('${j['like_count'] ?? 0}') ?? 0,
      liked: j['liked'] == true || j['liked'] == 1 || j['liked'] == '1',
      isMine: j['is_mine'] == true,
      isAuthor: j['is_author'] == true,
      canDelete: j['can_delete'] == true,
      createdAt: _parseTime(j['created_at']),
      userIsPro: j['user_is_pro'] == true,
    );
  }

  PostComment copyWith({bool? liked, int? likeCount}) => PostComment(
        id: id,
        postId: postId,
        parentId: parentId,
        userId: userId,
        userName: userName,
        userAvatar: userAvatar,
        body: body,
        imageUrl: imageUrl,
        localImagePath: localImagePath,
        likeCount: likeCount ?? this.likeCount,
        liked: liked ?? this.liked,
        isMine: isMine,
        isAuthor: isAuthor,
        canDelete: canDelete,
        createdAt: createdAt,
        pending: pending,
        userIsPro: userIsPro,
      );
}

/// Orders comments as threads: each top-level comment followed by its replies (oldest first).
/// Replies whose parent is gone (deleted or reported) are shown as top-level.
List<PostComment> threadComments(List<PostComment> comments) {
  final ids = {for (final c in comments) c.id};
  final tops = <PostComment>[];
  final replies = <int, List<PostComment>>{};
  for (final c in comments) {
    final p = c.parentId;
    if (p != null && ids.contains(p)) {
      (replies[p] ??= []).add(c);
    } else {
      tops.add(c);
    }
  }
  return [
    for (final t in tops) ...[t, ...?replies[t.id]],
  ];
}

/// Hashtags in [text], lower-cased and unique, matching the backend's extractHashtags().
final kHashtagRegex = RegExp(r'(?<![\p{L}\p{M}\p{N}_&])#([\p{L}\p{M}\p{N}_]{2,40})', unicode: true);

List<String> extractHashtags(String text) =>
    kHashtagRegex.allMatches(text).map((m) => m.group(1)!.toLowerCase()).toSet().toList();

class TrendingTag {
  final String tag;
  final int count;
  const TrendingTag(this.tag, this.count);
}

class PostFeedPage {
  final List<PostModel> posts;
  final bool hasMore;
  final int? beforeId;
  /// Next page for sort=top (offset paging); null otherwise.
  final int? nextOffset;
  const PostFeedPage(this.posts, this.hasMore, this.beforeId, [this.nextOffset]);
}
