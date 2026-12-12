import 'dart:io';
import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/post_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../services/api_service.dart';
import '../../services/post_service.dart';
import '../../utils/image_presets.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/chat_widgets.dart' show TgChatInput, AttachmentPreviewBar;
import '../../widgets/tg_widgets.dart';
import '../../widgets/user_profile_sheet.dart';
import 'post_card.dart';

/// What the post screen hands back to the feed.
class PostDetailResult {
  final PostModel? post;
  final bool removed;
  const PostDetailResult({this.post, this.removed = false});
}

class PostDetailScreen extends StatefulWidget {
  final PostModel? post;
  final int? postId; // when opened from a notification
  final bool focusComment;
  const PostDetailScreen({super.key, this.post, this.postId, this.focusComment = false})
      : assert(post != null || postId != null);

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _picker = ImagePicker();
  late PostModel? _post = widget.post;
  List<PostComment> _comments = [];
  bool _loading = true;
  bool _gone = false;
  String? _error;
  bool _removed = false;
  int _tempId = -1;
  PostComment? _replyTo; // comment being replied to
  String? _imagePath; // photo attached to the next comment
  final Set<int> _likeBusy = {};

  int get _id => widget.post?.id ?? widget.postId!;
  late final PostService _svc = PostService(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.focusComment) WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (post, comments) = await _svc.get(_id);
      if (!mounted) return;
      setState(() {
        _post = post;
        // Keep comments still sending; the server list doesn't have them yet.
        _comments = [...comments, ..._comments.where((c) => c.pending)];
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (e is DioException && e.response?.statusCode == 404) {
          _gone = true;
        } else {
          _error = apiErrorMessage(e);
        }
      });
    }
  }

  void _startReply(PostComment cm) {
    HapticFeedback.selectionClick();
    setState(() => _replyTo = cm);
    _focus.requestFocus();
  }

  Future<void> _pickImage() async {
    final source = await _pickSource();
    if (source == null) return;
    try {
      final f = await pickOptimizedImage(_picker, source, ImageUploadUse.chat);
      if (f != null && mounted) setState(() => _imagePath = f.path);
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not open the image picker.');
    }
  }

  Future<ImageSource?> _pickSource() async {
    ImageSource? picked;
    await showTgActions(context, title: 'Add a photo', actions: [
      TgAction(Icons.photo_library_outlined, 'Choose from gallery', () => picked = ImageSource.gallery),
      TgAction(Icons.photo_camera_outlined, 'Take a photo', () => picked = ImageSource.camera),
    ]);
    return picked;
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final post = _post;
    final imagePath = _imagePath;
    if ((text.isEmpty && imagePath == null) || post == null) return;
    final replyTo = _replyTo;
    final parentId = replyTo == null ? null : (replyTo.parentId ?? replyTo.id);
    final temp = PostComment(
      id: _tempId--,
      postId: post.id,
      parentId: parentId,
      userId: ApiService.currentUid ?? '',
      userName: 'You',
      body: text,
      localImagePath: imagePath,
      isMine: true,
      isAuthor: post.isMine,
      createdAt: DateTime.now(),
      pending: true,
    );
    _input.clear();
    setState(() {
      _comments = [..._comments, temp];
      _post = post.copyWith(commentCount: post.commentCount + 1);
      _replyTo = null;
      _imagePath = null;
    });
    if (parentId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });
    }
    try {
      String? url;
      if (imagePath != null) url = await _svc.uploadImage(imagePath);
      final (saved, count) = await _svc.comment(post.id, text, parentId: parentId, imageUrl: url);
      if (!mounted) return;
      setState(() {
        _comments = [for (final x in _comments) x.id == temp.id ? saved : x];
        _post = _post?.copyWith(commentCount: count);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _comments = _comments.where((x) => x.id != temp.id).toList();
        _post = _post?.copyWith(commentCount: (_post!.commentCount - 1).clamp(0, 1 << 30));
        // Put everything back so nothing typed is lost.
        if (_input.text.isEmpty) _input.text = text;
        _imagePath ??= imagePath;
        _replyTo ??= replyTo;
      });
      showTgSnack(context, apiErrorMessage(e, 'Comment not sent. Try again.'));
    }
  }

  Future<void> _toggleCommentLike(PostComment cm) async {
    if (cm.pending || _likeBusy.contains(cm.id)) return;
    HapticFeedback.selectionClick();
    final want = !cm.liked;
    void apply(PostComment Function(PostComment) f) =>
        setState(() => _comments = [for (final x in _comments) x.id == cm.id ? f(x) : x]);
    _likeBusy.add(cm.id);
    apply((x) => x.copyWith(liked: want, likeCount: (x.likeCount + (want ? 1 : -1)).clamp(0, 1 << 30)));
    try {
      final (liked, count) = await _svc.setCommentLiked(cm.id, want);
      if (mounted) apply((x) => x.copyWith(liked: liked, likeCount: count));
    } catch (e) {
      if (!mounted) return;
      apply((x) => x.copyWith(liked: cm.liked, likeCount: cm.likeCount));
      showTgSnack(context, apiErrorMessage(e));
    } finally {
      _likeBusy.remove(cm.id);
    }
  }

  void _commentMenu(PostComment cm) {
    if (cm.pending) return;
    HapticFeedback.mediumImpact();
    showTgActions(context, title: cm.body.isNotEmpty ? cm.body : 'Photo comment', actions: [
      TgAction(Icons.reply, 'Reply', () => _startReply(cm)),
      if (cm.body.isNotEmpty)
        TgAction(Icons.copy_outlined, 'Copy text', () async {
          await Clipboard.setData(ClipboardData(text: cm.body));
          if (mounted) showTgSnack(context, 'Copied');
        }),
      if (!cm.isMine)
        TgAction(Icons.person_outline, 'View profile', () => UserProfileSheet.show(context, userId: cm.userId)),
      if (cm.canDelete)
        TgAction(Icons.delete_outline, 'Delete comment', () async {
          final ok = await confirmTg(context,
              title: 'Delete comment?',
              message: 'This comment will be removed for everyone.',
              confirmLabel: 'Delete',
              danger: true);
          if (!ok || !mounted) return;
          final before = _comments;
          final beforePost = _post;
          setState(() {
            _comments = _comments.where((x) => x.id != cm.id).toList();
            _post = _post?.copyWith(commentCount: (_post!.commentCount - 1).clamp(0, 1 << 30));
            if (_replyTo?.id == cm.id) _replyTo = null;
          });
          try {
            await _svc.deleteComment(cm.id);
          } catch (e) {
            if (!mounted) return;
            setState(() {
              _comments = before;
              _post = beforePost;
            });
            showTgSnack(context, apiErrorMessage(e));
          }
        }, danger: true),
      if (!cm.isMine)
        TgAction(Icons.flag_outlined, 'Report comment', () async {
          final reason = await pickReportReason(context);
          if (reason == null || !mounted) return;
          try {
            await _svc.report(postId: cm.postId, commentId: cm.id, reason: reason);
            if (!mounted) return;
            setState(() => _comments = _comments.where((x) => x.id != cm.id).toList());
            showTgSnack(context, 'Thanks for reporting.');
          } catch (e) {
            if (mounted) showTgSnack(context, apiErrorMessage(e));
          }
        }, danger: true),
    ]);
  }

  void _close() => Navigator.pop(context, PostDetailResult(post: _post, removed: _removed || _gone));

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          leading: BackButton(onPressed: _close),
          title: const Text('Post'),
        ),
        body: _body(),
      ),
    );
  }

  Widget _body() {
    final c = context.tg;
    if (_gone) {
      return const TgEmptyState(
        icon: Icons.visibility_off_outlined,
        title: 'This post is no longer available',
        message: 'It may have been deleted by its author or removed after reports.',
      );
    }
    final post = _post;
    if (post == null) {
      return _loading
          ? const TgSkeletonList(count: 3)
          : TgEmptyState(
              icon: Icons.cloud_off_outlined,
              title: "Couldn't load the post",
              message: _error,
              actionLabel: 'Try again',
              onAction: () {
                setState(() => _loading = true);
                _load();
              });
    }
    final threaded = threadComments(_comments);
    final byId = {for (final x in _comments) x.id: x};
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: kPrimary,
            onRefresh: _load,
            child: ListView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                PostCard(
                  post: post,
                  expanded: true,
                  onOpen: () => _focus.requestFocus(),
                  onChanged: (p) => _post = p,
                  onRemoved: () {
                    _removed = true;
                    _close();
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                  child: Text(
                    post.commentCount == 0
                        ? 'Comments'
                        : '${post.commentCount} ${post.commentCount == 1 ? 'comment' : 'comments'}',
                    style: tgStyle(14, w: FontWeight.w600, color: c.sub),
                  ),
                ),
                if (_loading && _comments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: kPrimary)),
                  )
                else if (_comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: Column(
                      children: [
                        Icon(Icons.mode_comment_outlined, size: 36, color: c.hint),
                        const SizedBox(height: 8),
                        Text('No comments yet', style: tgStyle(15, w: FontWeight.w600, color: c.text)),
                        const SizedBox(height: 2),
                        Text('Start the discussion.', style: tgStyle(13.5, color: c.sub)),
                      ],
                    ),
                  )
                else
                  Container(
                    color: c.surface,
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      children: [
                        for (final cm in threaded)
                          _CommentTile(
                            key: ValueKey(cm.id),
                            comment: cm,
                            isReply: cm.parentId != null && byId.containsKey(cm.parentId),
                            onLongPress: () => _commentMenu(cm),
                            onReply: () => _startReply(cm),
                            onLike: () => _toggleCommentLike(cm),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_replyTo != null) _ReplyingBar(name: _replyTo!.isMine ? 'yourself' : _replyTo!.userName, onClose: () => setState(() => _replyTo = null)),
        if (_imagePath != null) AttachmentPreviewBar(path: _imagePath!, onClear: () => setState(() => _imagePath = null)),
        TgChatInput(
          controller: _input,
          focusNode: _focus,
          onSend: _send,
          canSendEmpty: _imagePath != null,
          hint: _replyTo != null ? 'Write a reply…' : 'Add a comment…',
          leading: IconButton(
            icon: Icon(Icons.add_photo_alternate_outlined, color: c.sub),
            tooltip: 'Add photo',
            onPressed: _pickImage,
          ),
        ),
      ],
    );
  }
}

class _ReplyingBar extends StatelessWidget {
  final String name;
  final VoidCallback onClose;
  const _ReplyingBar({required this.name, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      color: c.surface,
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
      child: Row(
        children: [
          const Icon(Icons.reply, size: 18, color: kPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Replying to ', style: tgStyle(13.5, color: c.sub)),
                TextSpan(text: name, style: tgStyle(13.5, w: FontWeight.w600, color: kPrimary)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 19, color: c.sub),
            tooltip: 'Cancel reply',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  final PostComment comment;
  final bool isReply;
  final VoidCallback onLongPress;
  final VoidCallback onReply;
  final VoidCallback onLike;
  const _CommentTile({
    super.key,
    required this.comment,
    required this.isReply,
    required this.onLongPress,
    required this.onReply,
    required this.onLike,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final cm = comment;
    final likeColor = cm.liked ? const Color(0xFFE5484D) : c.hint;
    final metaStyle = tgStyle(12.5, w: FontWeight.w600, color: c.sub);
    return InkWell(
      onLongPress: onLongPress,
      child: Opacity(
        opacity: cm.pending ? 0.6 : 1,
        child: Padding(
          padding: EdgeInsets.fromLTRB(isReply ? 58 : 14, 10, 4, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TgAvatar(
                name: cm.isMine ? 'Me' : cm.userName,
                imageUrl: cm.userAvatar,
                size: isReply ? 28 : 34,
                onTap: cm.isMine ? null : () => UserProfileSheet.show(context, userId: cm.userId),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(cm.isMine ? 'You' : cm.userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tgStyle(14, w: FontWeight.w600, color: c.text)),
                        ),
                        if (cm.userIsPro) ...[const SizedBox(width: 5), const ProBadge(size: 8.5)],
                        if (cm.isAuthor) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: kPrimary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('Author', style: tgStyle(11, w: FontWeight.w600, color: kPrimary)),
                          ),
                        ],
                      ],
                    ),
                    if (cm.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text.rich(threadRichText(context, cm.body, tgStyle(15, color: c.text, height: 1.35))),
                    ],
                    if (cm.imageUrl != null || cm.localImagePath != null) ...[
                      const SizedBox(height: 6),
                      _CommentImage(url: cm.imageUrl, localPath: cm.localImagePath),
                    ],
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(cm.pending ? 'Sending…' : timeAgo(cm.createdAt), style: tgStyle(12.5, color: c.hint)),
                        if (!cm.pending) ...[
                          if (cm.likeCount > 0) ...[
                            const SizedBox(width: 14),
                            Text(cm.likeCount == 1 ? '1 like' : '${cm.likeCount} likes', style: metaStyle),
                          ],
                          InkWell(
                            onTap: onReply,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                              child: Text('Reply', style: metaStyle),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (!cm.pending)
                IconButton(
                  icon: Icon(cm.liked ? Icons.favorite : Icons.favorite_border, size: 17, color: likeColor),
                  tooltip: cm.liked ? 'Unlike' : 'Like',
                  visualDensity: VisualDensity.compact,
                  onPressed: onLike,
                )
              else
                const SizedBox(width: 40),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommentImage extends StatelessWidget {
  final String? url;
  final String? localPath;
  const _CommentImage({this.url, this.localPath});

  @override
  Widget build(BuildContext context) {
    if (url != null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: PostImage(url: url!, maxHeight: 240),
      );
    }
    if (localPath == null || kIsWeb) return const SizedBox();
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.file(File(localPath!), width: 200, height: 160, fit: BoxFit.cover),
    );
  }
}
