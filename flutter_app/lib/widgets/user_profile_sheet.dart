import 'package:flutter/material.dart';
import 'cached_image.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/social_models.dart';
import '../models/user_model.dart';
import '../screens/matching/direct_chat_screen.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import 'story_widgets.dart';
import 'pro_widgets.dart';
import 'tg_widgets.dart';

String _cap(String? s) => (s == null || s.isEmpty) ? '' : '${s[0].toUpperCase()}${s.substring(1)}';

/// Telegram-style user profile sheet showing avatar, story ring, study info, and aspirant details.
class UserProfileSheet extends StatefulWidget {
  final String userId;
  final GroupMemberInfo? initialUser;

  const UserProfileSheet({super.key, required this.userId, this.initialUser});

  static Future<void> show(
    BuildContext context, {
    required String userId,
    GroupMemberInfo? initialUser,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => UserProfileSheet(userId: userId, initialUser: initialUser),
    );
  }

  @override
  State<UserProfileSheet> createState() => _UserProfileSheetState();
}

class _UserProfileSheetState extends State<UserProfileSheet> {
  UserProfileData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ChatService().fetchUserProfile(context.read<ApiService>(), widget.userId);
      if (mounted) {
        setState(() {
          _data = res;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = apiErrorMessage(e);
        });
      }
    }
  }

  void _openStories(GroupMemberInfo u, List<UserStory> stories) {
    if (stories.isEmpty) return;
    final me = u.id == ApiService.currentUid;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewerScreen(
          groups: [
            StoryGroup(
              userId: u.id,
              userName: u.name,
              avatarUrl: u.avatarUrl,
              exam: u.exam,
              isMe: me,
              hasUnseen: stories.any((s) => !s.seen),
              stories: stories,
            ),
          ],
          onChanged: _load,
        ),
      ),
    );
  }

  void _zoomAvatar(String url) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(child: InteractiveViewer(child: cachedImage(url, fit: BoxFit.contain))),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final u = _data?.user ?? widget.initialUser;
    final stories = _data?.stories ?? const <UserStory>[];
    final asp = _data?.aspirant;
    final hasStory = stories.isNotEmpty || (u?.hasStory ?? false);

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.86),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: c.surface,
              child: Column(
                children: [
                  const TgSheetHandle(),
                  if (u != null) ...[
                    const SizedBox(height: 6),
                    TgAvatar(
                      name: u.name,
                      size: 80,
                      imageUrl: u.avatarUrl,
                      hasStory: hasStory,
                      storySeen: stories.isNotEmpty && stories.every((s) => s.seen),
                      onTap: stories.isNotEmpty
                          ? () => _openStories(u, stories)
                          : (u.avatarUrl != null ? () => _zoomAvatar(u.avatarUrl!) : null),
                    ),
                    const SizedBox(height: 10),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: Text(u.name, style: tgStyle(20, w: FontWeight.w600))),
                      if (u.isPro) ...[const SizedBox(width: 8), const ProBadge(size: 11)],
                    ]),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (u.exam.isNotEmpty) u.exam,
                        if (u.targetYear != null) '${u.targetYear}',
                        if ((u.city ?? '').isNotEmpty) u.city!,
                      ].join(' · '),
                      style: tgStyle(14, color: c.sub),
                    ),
                    if (stories.isNotEmpty || u.id != ApiService.currentUid) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          if (stories.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: () => _openStories(u, stories),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                shape: const StadiumBorder(),
                              ),
                              icon: const Icon(Icons.play_circle_outline, size: 18),
                              label: Text('View ${stories.length} ${stories.length == 1 ? 'story' : 'stories'}'),
                            ),
                          if (u.id != ApiService.currentUid)
                            FilledButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DirectChatScreen(
                                      peer: UserModel(
                                        id: u.id,
                                        name: u.name,
                                        avatarUrl: u.avatarUrl,
                                        phone: '',
                                        exam: u.exam,
                                        targetYear: u.targetYear,
                                        city: u.city,
                                        level: u.level,
                                        studyTime: u.studyTime,
                                        studyStyle: u.studyStyle,
                                        streak: u.streak,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(horizontal: 18),
                                shape: const StadiumBorder(),
                              ),
                              icon: const Icon(Icons.chat_bubble_outline, size: 17),
                              label: const Text('Message'),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                  ],
                ],
              ),
            ),
            if (_loading && u == null)
              const Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())
            else if (_error != null && u == null)
              Padding(padding: const EdgeInsets.all(20), child: TgInlineError(_error!))
            else if (u != null)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(top: 10, bottom: 16),
                  children: [
                    TgSection(
                      header: 'Study info',
                      children: [
                        if (u.exam.isNotEmpty)
                          TgSettingsRow(icon: Icons.school_outlined, title: u.exam, subtitle: 'Target exam'),
                        TgSettingsRow(
                          icon: Icons.trending_up,
                          title: _cap(u.level),
                          subtitle: 'Preparation level',
                        ),
                        if (u.studyTime != null)
                          TgSettingsRow(
                            icon: Icons.schedule,
                            title: _cap(u.studyTime!),
                            subtitle: 'Preferred study time',
                          ),
                        if (u.studyStyle != null)
                          TgSettingsRow(
                            icon: Icons.record_voice_over_outlined,
                            title: u.studyStyle == 'silent' ? 'Silent study' : 'Group discussion',
                            subtitle: 'Study style',
                          ),
                        TgSettingsRow(
                          icon: Icons.local_fire_department_outlined,
                          title: '${u.streak} ${u.streak == 1 ? 'day' : 'days'}',
                          subtitle: 'Study streak',
                          showDivider: false,
                        ),
                      ],
                    ),
                    if (asp != null) ...[
                      const SizedBox(height: 12),
                      TgSection(
                        header: 'Aspirant details',
                        children: [
                          if ((asp['branch'] ?? '').toString().isNotEmpty)
                            TgSettingsRow(
                              icon: Icons.account_tree_outlined,
                              title: asp['branch'].toString(),
                              subtitle: 'Branch / stream',
                            ),
                          if ((asp['goal'] ?? '').toString().isNotEmpty)
                            TgSettingsRow(
                              icon: Icons.flag_outlined,
                              title: asp['goal'].toString(),
                              subtitle: 'Goal',
                            ),
                          if (asp['weak_subjects'] is List && (asp['weak_subjects'] as List).isNotEmpty)
                            TgSettingsRow(
                              icon: Icons.menu_book_outlined,
                              title: (asp['weak_subjects'] as List).join(', '),
                              subtitle: 'Focus subjects',
                              showDivider: !(asp['strong_subjects'] is List &&
                                  (asp['strong_subjects'] as List).isNotEmpty),
                            ),
                          if (asp['strong_subjects'] is List && (asp['strong_subjects'] as List).isNotEmpty)
                            TgSettingsRow(
                              icon: Icons.verified_outlined,
                              title: (asp['strong_subjects'] as List).join(', '),
                              subtitle: 'Strong subjects',
                              showDivider: false,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
