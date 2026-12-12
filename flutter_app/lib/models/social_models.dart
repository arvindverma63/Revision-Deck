import 'group_message_model.dart';
import 'group_model.dart';

class UserStory {
  final int id;
  final String imageUrl;
  final String? caption;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool seen;
  final int? viewsCount;

  const UserStory({
    required this.id,
    required this.imageUrl,
    this.caption,
    required this.createdAt,
    required this.expiresAt,
    this.seen = false,
    this.viewsCount,
  });

  UserStory copyWith({bool? seen}) => UserStory(
        id: id,
        imageUrl: imageUrl,
        caption: caption,
        createdAt: createdAt,
        expiresAt: expiresAt,
        seen: seen ?? this.seen,
        viewsCount: viewsCount,
      );

  factory UserStory.fromJson(Map<String, dynamic> json) {
    final cap = (json['caption'] ?? '').toString().trim();
    return UserStory(
      id: (json['id'] as num).toInt(),
      imageUrl: (json['image_url'] ?? '').toString(),
      caption: cap.isEmpty ? null : cap,
      createdAt: (DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now()).toLocal(),
      expiresAt: (DateTime.tryParse((json['expires_at'] ?? '').toString()) ?? DateTime.now()).toLocal(),
      seen: json['seen'] == true || json['seen'] == 1,
      viewsCount: (json['views_count'] as num?)?.toInt(),
    );
  }
}

class StoryGroup {
  final String userId;
  final String userName;
  final String? avatarUrl;
  final String exam;
  final bool isMe;
  final bool hasUnseen;
  final List<UserStory> stories;

  const StoryGroup({
    required this.userId,
    required this.userName,
    this.avatarUrl,
    this.exam = '',
    this.isMe = false,
    this.hasUnseen = false,
    required this.stories,
  });

  factory StoryGroup.fromJson(Map<String, dynamic> json) {
    final av = (json['avatar_url'] ?? '').toString().trim();
    final rawStories = (json['stories'] as List?) ?? const [];
    return StoryGroup(
      userId: (json['user_id'] ?? '').toString(),
      userName: (json['user_name'] ?? 'Student').toString(),
      avatarUrl: av.isEmpty ? null : av,
      exam: (json['exam'] ?? '').toString(),
      isMe: json['is_me'] == true,
      hasUnseen: json['has_unseen'] == true,
      stories: rawStories
          .map((s) => UserStory.fromJson(Map<String, dynamic>.from(s as Map)))
          .toList(),
    );
  }
}

class GroupMemberInfo {
  final String id;
  final String name;
  final String? avatarUrl;
  final String exam;
  final int? targetYear;
  final String? city;
  final String level;
  final String? studyTime;
  final String? studyStyle;
  final int streak;
  final bool isCreator;
  final bool hasStory;
  final bool isPro;

  const GroupMemberInfo({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.exam = '',
    this.targetYear,
    this.city,
    this.level = 'beginner',
    this.studyTime,
    this.studyStyle,
    this.streak = 0,
    this.isCreator = false,
    this.hasStory = false,
    this.isPro = false,
  });

  factory GroupMemberInfo.fromJson(Map<String, dynamic> json) {
    final av = (json['avatar_url'] ?? '').toString().trim();
    return GroupMemberInfo(
      id: (json['id'] ?? '').toString(),
      name: ((json['name'] ?? '').toString().trim().isEmpty) ? 'Student' : json['name'].toString(),
      avatarUrl: av.isEmpty ? null : av,
      exam: (json['exam'] ?? '').toString(),
      targetYear: (json['target_year'] as num?)?.toInt(),
      city: (json['city'] ?? '').toString().trim().isEmpty ? null : json['city'].toString(),
      level: (json['level'] ?? 'beginner').toString(),
      studyTime: (json['study_time'] ?? '').toString().trim().isEmpty ? null : json['study_time'].toString(),
      studyStyle: (json['study_style'] ?? '').toString().trim().isEmpty ? null : json['study_style'].toString(),
      streak: (json['streak'] as num?)?.toInt() ?? 0,
      isCreator: json['is_creator'] == true,
      hasStory: json['has_story'] == true,
      isPro: json['is_pro'] == true,
    );
  }
}

class GroupMediaItem {
  final int messageId;
  final String userName;
  final String caption;
  final String imageUrl;
  final String thumbUrl;
  final DateTime createdAt;

  const GroupMediaItem({
    required this.messageId,
    required this.userName,
    required this.caption,
    required this.imageUrl,
    String? thumbUrl,
    required this.createdAt,
  }) : thumbUrl = thumbUrl ?? imageUrl;

  factory GroupMediaItem.fromJson(Map<String, dynamic> json) {
    final img = (json['image_url'] ?? '').toString();
    final thumb = (json['thumb_url'] ?? '').toString().trim();
    return GroupMediaItem(
      messageId: (json['message_id'] as num).toInt(),
      userName: (json['user_name'] ?? 'Student').toString(),
      caption: (json['caption'] ?? '').toString(),
      imageUrl: img,
      thumbUrl: thumb.isEmpty ? img : thumb,
      createdAt: (DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now()).toLocal(),
    );
  }
}

class GroupLinkItem {
  final int messageId;
  final String userName;
  final String message;
  final List<String> urls;
  final DateTime createdAt;

  const GroupLinkItem({
    required this.messageId,
    required this.userName,
    required this.message,
    required this.urls,
    required this.createdAt,
  });

  factory GroupLinkItem.fromJson(Map<String, dynamic> json) => GroupLinkItem(
        messageId: (json['message_id'] as num).toInt(),
        userName: (json['user_name'] ?? 'Student').toString(),
        message: (json['message'] ?? '').toString(),
        urls: ((json['urls'] as List?) ?? const []).map((e) => e.toString()).toList(),
        createdAt: (DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now()).toLocal(),
      );
}

class GroupPollItem {
  final int messageId;
  final String userName;
  final DateTime createdAt;
  final GroupPoll poll;

  const GroupPollItem({
    required this.messageId,
    required this.userName,
    required this.createdAt,
    required this.poll,
  });

  factory GroupPollItem.fromJson(Map<String, dynamic> json) => GroupPollItem(
        messageId: (json['message_id'] as num).toInt(),
        userName: (json['user_name'] ?? 'Student').toString(),
        createdAt: (DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now()).toLocal(),
        poll: GroupPoll.fromJson(Map<String, dynamic>.from(json['poll'] as Map)),
      );
}

class GroupInfoData {
  final GroupModel? group;
  final bool isCreator;
  final String inviteCode;
  final String inviteLink;
  final List<GroupMemberInfo> members;
  final List<GroupMediaItem> media;
  final List<GroupLinkItem> links;
  final List<GroupPollItem> polls;
  final int maxMembers;
  final bool creatorIsPro;

  const GroupInfoData({
    this.group,
    this.isCreator = false,
    this.inviteCode = '',
    this.inviteLink = '',
    required this.members,
    required this.media,
    required this.links,
    required this.polls,
    this.maxMembers = 15,
    this.creatorIsPro = false,
  });

  factory GroupInfoData.fromJson(Map<String, dynamic> json) {
    final rawGroup = json['group'];
    final gMap = rawGroup is Map ? Map<String, dynamic>.from(rawGroup) : null;
    return GroupInfoData(
      group: gMap != null ? GroupModel.fromJson(gMap) : null,
      isCreator: gMap?['is_creator'] == true,
      inviteCode: (gMap?['invite_code'] ?? '').toString(),
      inviteLink: (gMap?['invite_link'] ?? '').toString(),
      maxMembers: (gMap?['max_members'] as num?)?.toInt() ?? 15,
      creatorIsPro: gMap?['creator_is_pro'] == true,
      members: ((json['members'] as List?) ?? const [])
          .map((e) => GroupMemberInfo.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      media: ((json['media'] as List?) ?? const [])
          .map((e) => GroupMediaItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      links: ((json['links'] as List?) ?? const [])
          .map((e) => GroupLinkItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      polls: ((json['polls'] as List?) ?? const [])
          .map((e) => GroupPollItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

class UserProfileData {
  final GroupMemberInfo user;
  final Map<String, dynamic>? aspirant;
  final List<UserStory> stories;

  const UserProfileData({
    required this.user,
    this.aspirant,
    this.stories = const [],
  });

  factory UserProfileData.fromJson(Map<String, dynamic> json) => UserProfileData(
        user: GroupMemberInfo.fromJson(Map<String, dynamic>.from(json['user'] as Map)),
        aspirant: json['aspirant'] is Map ? Map<String, dynamic>.from(json['aspirant'] as Map) : null,
        stories: ((json['stories'] as List?) ?? const [])
            .map((e) => UserStory.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// Extracts URLs from chat text and normalizes bare `www.` URLs to `https://`.
final RegExp kUrlRegex = RegExp(r'\b((?:https?:\/\/|www\.)[^\s<>"\x27\)]+)', caseSensitive: false);

String normalizeLinkUrl(String raw) {
  final trimmed = raw.replaceAll(RegExp(r'[.,!?;:]+$'), '');
  return trimmed.toLowerCase().startsWith('www.') ? 'https://$trimmed' : trimmed;
}

List<String> extractUrls(String text) =>
    kUrlRegex.allMatches(text).map((m) => normalizeLinkUrl(m.group(0)!)).toSet().toList();
