import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/schedule_model.dart' show timeAgo;
import '../models/social_models.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import '../utils/image_presets.dart';
import 'tg_widgets.dart';

/// Shared helper to pick a photo, preview with optional caption, and upload a 24h story.
Future<bool> postStoryFlow(BuildContext context) async {
  final picker = ImagePicker();
  ImageSource? source;
  await showTgActions(
    context,
    title: 'Add to your story',
    actions: [
      TgAction(Icons.photo_library_outlined, 'Choose from gallery', () => source = ImageSource.gallery),
      TgAction(Icons.photo_camera_outlined, 'Take a photo', () => source = ImageSource.camera),
    ],
  );
  if (source == null || !context.mounted) return false;

  XFile? file;
  try {
    file = await pickOptimizedImage(picker, source!, ImageUploadUse.story);
  } catch (_) {
    if (context.mounted) showTgSnack(context, 'Could not open image picker.');
    return false;
  }
  if (file == null || !context.mounted) return false;

  final captionCtrl = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Post story (24h)'),
      content: SizedBox(
        width: 280,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: kIsWeb
                    ? const SizedBox(height: 180, width: 280, child: Center(child: Icon(Icons.image, size: 48)))
                    : Image.file(File(file!.path), height: 220, width: 280, fit: BoxFit.cover),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: captionCtrl,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Add a caption (optional)', counterText: ''),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Post')),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) {
    captionCtrl.dispose();
    return false;
  }

  final caption = captionCtrl.text.trim();
  captionCtrl.dispose();

  showTgSnack(context, 'Uploading story...');
  try {
    await ChatService().createStory(
      context.read<ApiService>(),
      filePath: file.path,
      caption: caption,
    );
    if (context.mounted) showTgSnack(context, 'Story posted for 24 hours!');
    return true;
  } catch (e) {
    if (context.mounted) showTgSnack(context, apiErrorMessage(e));
    return false;
  }
}

/// Telegram-style horizontal stories strip placed at the top of GroupsScreen.
class StoriesStrip extends StatelessWidget {
  final List<StoryGroup> groups;
  final String myName;
  final String? myAvatarUrl;
  final VoidCallback onAddStory;
  final void Function(int groupIndex) onOpenStory;

  const StoriesStrip({
    super.key,
    required this.groups,
    required this.myName,
    this.myAvatarUrl,
    required this.onAddStory,
    required this.onOpenStory,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final myIndex = groups.indexWhere((g) => g.isMe);
    final myGroup = myIndex >= 0 ? groups[myIndex] : null;
    final others = [
      for (var i = 0; i < groups.length; i++)
        if (!groups[i].isMe) (i, groups[i]),
    ];

    return Container(
      height: 100,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.divider, width: 0.7)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        children: [
          _MyStoryTile(
            name: myName,
            avatarUrl: myAvatarUrl,
            hasStory: myGroup != null && myGroup.stories.isNotEmpty,
            onTapAvatar: myGroup != null && myGroup.stories.isNotEmpty
                ? () => onOpenStory(myIndex)
                : onAddStory,
            onTapAdd: onAddStory,
          ),
          if (others.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 14, top: 8, bottom: 20),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onAddStory,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.divider, width: 0.7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.auto_stories_outlined, size: 18, color: kPrimary),
                      const SizedBox(width: 8),
                      Text(
                        'Share a 24h study story',
                        style: tgStyle(13, w: FontWeight.w500, color: c.sub),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          for (final item in others)
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: _PeerStoryTile(
                group: item.$2,
                onTap: () => onOpenStory(item.$1),
              ),
            ),
        ],
      ),
    );
  }
}

class _MyStoryTile extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final bool hasStory;
  final VoidCallback onTapAvatar;
  final VoidCallback onTapAdd;

  const _MyStoryTile({
    required this.name,
    this.avatarUrl,
    required this.hasStory,
    required this.onTapAvatar,
    required this.onTapAdd,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return SizedBox(
      width: 66,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              TgAvatar(
                name: name.isEmpty ? 'Me' : name,
                size: hasStory ? 50 : 54,
                imageUrl: avatarUrl,
                hasStory: hasStory,
                storySeen: false,
                onTap: onTapAvatar,
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: GestureDetector(
                  onTap: onTapAdd,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: kPrimary,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.surface, width: 2),
                    ),
                    child: const Icon(Icons.add, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Flexible(
            child: Text(
              hasStory ? 'Your story' : 'Add story',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tgStyle(12, color: c.sub),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeerStoryTile extends StatelessWidget {
  final StoryGroup group;
  final VoidCallback onTap;

  const _PeerStoryTile({required this.group, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final firstName = group.userName.trim().split(' ').first;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 66,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TgAvatar(
              name: group.userName,
              size: 50,
              imageUrl: group.avatarUrl,
              hasStory: true,
              storySeen: !group.hasUnseen,
            ),
            const SizedBox(height: 4),
            Flexible(
              child: Text(
                firstName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tgStyle(
                  12,
                  w: group.hasUnseen ? FontWeight.w600 : FontWeight.w400,
                  color: group.hasUnseen ? c.text : c.sub,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen Telegram-style 24h story viewer with auto-advance, tap nav, and view counter.
class StoryViewerScreen extends StatefulWidget {
  final List<StoryGroup> groups;
  final int initialGroupIndex;
  final VoidCallback? onChanged;

  const StoryViewerScreen({
    super.key,
    required this.groups,
    this.initialGroupIndex = 0,
    this.onChanged,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> with SingleTickerProviderStateMixin {
  late int _groupIdx = widget.initialGroupIndex.clamp(0, widget.groups.length - 1);
  int _storyIdx = 0;
  late final AnimationController _progress =
      AnimationController(vsync: this, duration: const Duration(seconds: 5));
  final _chat = ChatService();

  StoryGroup get _group => widget.groups[_groupIdx];
  UserStory get _story => _group.stories[_storyIdx];

  @override
  void initState() {
    super.initState();
    final firstUnseen = _group.stories.indexWhere((s) => !s.seen);
    if (firstUnseen > 0) _storyIdx = firstUnseen;
    _progress.addStatusListener((status) {
      if (status == AnimationStatus.completed) _next();
    });
    _startStory();
  }

  void _startStory() {
    _progress.forward(from: 0);
    if (!_group.isMe) {
      _chat.markStoryViewed(context.read<ApiService>(), _story.id);
    }
  }

  void _next() {
    if (_storyIdx + 1 < _group.stories.length) {
      setState(() => _storyIdx++);
      _startStory();
    } else if (_groupIdx + 1 < widget.groups.length) {
      setState(() {
        _groupIdx++;
        _storyIdx = 0;
      });
      _startStory();
    } else {
      if (mounted) Navigator.pop(context);
    }
  }

  void _prev() {
    if (_storyIdx > 0) {
      setState(() => _storyIdx--);
      _startStory();
    } else if (_groupIdx > 0) {
      setState(() {
        _groupIdx--;
        _storyIdx = widget.groups[_groupIdx].stories.length - 1;
      });
      _startStory();
    } else {
      _startStory();
    }
  }

  Future<void> _deleteCurrent() async {
    _progress.stop();
    final ok = await confirmTg(
      context,
      title: 'Delete story',
      message: 'Remove this story now?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!ok || !mounted) {
      _progress.forward();
      return;
    }
    try {
      await _chat.deleteStory(context.read<ApiService>(), _story.id);
      widget.onChanged?.call();
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showTgSnack(context, apiErrorMessage(e));
        _progress.forward();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _group;
    final s = _story;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onLongPressStart: (_) => _progress.stop(),
        onLongPressEnd: (_) => _progress.forward(),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 350) Navigator.pop(context);
        },
        onTapUp: (d) {
          final width = MediaQuery.sizeOf(context).width;
          if (d.globalPosition.dx < width * 0.32) {
            _prev();
          } else {
            _next();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              s.imageUrl,
              fit: BoxFit.contain,
              loadingBuilder: (_, child, p) => p == null
                  ? child
                  : const Center(child: CircularProgressIndicator(color: Colors.white)),
              errorBuilder: (_, __, ___) => const Center(
                child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
              ),
            ),
            // Top gradient + progress + header
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          for (var i = 0; i < g.stories.length; i++)
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(right: i == g.stories.length - 1 ? 0 : 4),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: i == _storyIdx
                                      ? AnimatedBuilder(
                                          animation: _progress,
                                          builder: (_, __) => LinearProgressIndicator(
                                            value: _progress.value,
                                            minHeight: 2.5,
                                            backgroundColor: Colors.white30,
                                            valueColor: const AlwaysStoppedAnimation(Colors.white),
                                          ),
                                        )
                                      : LinearProgressIndicator(
                                          value: i < _storyIdx ? 1.0 : 0.0,
                                          minHeight: 2.5,
                                          backgroundColor: Colors.white30,
                                          valueColor: const AlwaysStoppedAnimation(Colors.white),
                                        ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          TgAvatar(name: g.userName, size: 36, imageUrl: g.avatarUrl),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g.isMe ? 'Your story' : g.userName,
                                    style: tgStyle(15, w: FontWeight.w600, color: Colors.white)),
                                Text('${timeAgo(s.createdAt)} ago',
                                    style: tgStyle(12, color: Colors.white70)),
                              ],
                            ),
                          ),
                          if (g.isMe)
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.white),
                              tooltip: 'Delete story',
                              onPressed: _deleteCurrent,
                            ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.white),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Bottom caption + views
            if (s.caption != null || (g.isMe && s.viewsCount != null))
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 32, 20, 20),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (s.caption != null)
                          Text(
                            s.caption!,
                            textAlign: TextAlign.center,
                            style: tgStyle(15.5, color: Colors.white, height: 1.35),
                          ),
                        if (g.isMe && s.viewsCount != null) ...[
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.visibility_outlined, size: 16, color: Colors.white70),
                              const SizedBox(width: 5),
                              Text(
                                '${s.viewsCount} ${s.viewsCount == 1 ? 'view' : 'views'}',
                                style: tgStyle(13, color: Colors.white70),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }
}
