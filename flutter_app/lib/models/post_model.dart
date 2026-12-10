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
    );
  }

  PostModel copyWith({bool? liked, int? likeCount, int? commentCount}) => PostModel(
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
      );
}

class PostComment {
  final int id;
  final int postId;
  final String userId;
  final String userName;
  final String? userAvatar;
  final String body;
  final bool isMine;
  final bool isAuthor;
  final bool canDelete;
  final DateTime createdAt;
  final bool pending;

  const PostComment({
    required this.id,
    required this.postId,
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.body,
    this.isMine = false,
    this.isAuthor = false,
    this.canDelete = false,
    required this.createdAt,
    this.pending = false,
  });

  factory PostComment.fromJson(Map<String, dynamic> j) {
    final av = (j['user_avatar'] ?? '').toString().trim();
    final name = (j['user_name'] ?? '').toString().trim();
    return PostComment(
      id: int.tryParse('${j['id']}') ?? 0,
      postId: int.tryParse('${j['post_id']}') ?? 0,
      userId: (j['user_id'] ?? '').toString(),
      userName: name.isEmpty ? 'Student' : name,
      userAvatar: av.isEmpty ? null : av,
      body: (j['body'] ?? '').toString(),
      isMine: j['is_mine'] == true,
      isAuthor: j['is_author'] == true,
      canDelete: j['can_delete'] == true,
      createdAt: _parseTime(j['created_at']),
    );
  }
}

class PostFeedPage {
  final List<PostModel> posts;
  final bool hasMore;
  final int? beforeId;
  const PostFeedPage(this.posts, this.hasMore, this.beforeId);
}
