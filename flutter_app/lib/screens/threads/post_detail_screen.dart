import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/post_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../services/api_service.dart';
import '../../services/post_service.dart';
import '../../widgets/chat_widgets.dart' show TgChatInput;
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
  late PostModel? _post = widget.post;
  List<PostComment> _comments = [];
  bool _loading = true;
  bool _gone = false;
  String? _error;
  bool _removed = false;
  int _tempId = -1;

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
        _comments = comments;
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

  Future<void> _send() async {
    final text = _input.text.trim();
    final post = _post;
    if (text.isEmpty || post == null) return;
    final uid = ApiService.currentUid ?? '';
    final temp = PostComment(
      id: _tempId--,
      postId: post.id,
      userId: uid,
      userName: 'You',
      body: text,
      isMine: true,
      isAuthor: post.isMine,
      createdAt: DateTime.now(),
      pending: true,
    );
    _input.clear();
    setState(() {
      _comments = [..._comments, temp];
      _post = post.copyWith(commentCount: post.commentCount + 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
    try {
      final (saved, count) = await _svc.comment(post.id, text);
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
      });
      if (_input.text.isEmpty) _input.text = text;
      showTgSnack(context, apiErrorMessage(e, "Comment not sent. Try again."));
    }
  }

  void _commentMenu(PostComment cm) {
    if (cm.pending) return;
    HapticFeedback.mediumImpact();
    showTgActions(context, title: cm.body, actions: [
      TgAction(Icons.copy_outlined, 'Copy text', () async {
        await Clipboard.setData(ClipboardData(text: cm.body));
        if (mounted) showTgSnack(context, 'Copied');
      }),
      if (!cm.isMine)
        TgAction(Icons.person_outline, 'View profile', () => UserProfileSheet.show(context, userId: cm.userId)),
      if (cm.canDelete)
        TgAction(Icons.delete_outline, 'Delete comment', () async {
          final ok = await confirmTg(context, title: 'Delete comment?', message: 'This comment will be removed for everyone.', confirmLabel: 'Delete', danger: true);
          if (!ok || !mounted) return;
          final before = _comments;
          setState(() {
            _comments = _comments.where((x) => x.id != cm.id).toList();
            _post = _post?.copyWith(commentCount: (_post!.commentCount - 1).clamp(0, 1 << 30));
          });
          try {
            await _svc.deleteComment(cm.id);
          } catch (e) {
            if (!mounted) return;
            setState(() {
              _comments = before;
              _post = _post?.copyWith(commentCount: _post!.commentCount + 1);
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
          : TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load the post", message: _error,
              actionLabel: 'Try again', onAction: () {
                setState(() => _loading = true);
                _load();
              });
    }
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
                    child: Column(
                      children: [
                        for (var i = 0; i < _comments.length; i++)
                          _CommentTile(
                            comment: _comments[i],
                            showDivider: i < _comments.length - 1,
                            onLongPress: () => _commentMenu(_comments[i]),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        TgChatInput(
          controller: _input,
          focusNode: _focus,
          onSend: _send,
          hint: 'Add a comment…',
          leading: const SizedBox(width: 14),
        ),
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  final PostComment comment;
  final bool showDivider;
  final VoidCallback onLongPress;
  const _CommentTile({required this.comment, required this.showDivider, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final cm = comment;
    return InkWell(
      onLongPress: onLongPress,
      child: Opacity(
        opacity: cm.pending ? 0.6 : 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TgAvatar(
                name: cm.isMine ? 'Me' : cm.userName,
                imageUrl: cm.userAvatar,
                size: 34,
                onTap: cm.isMine ? null : () => UserProfileSheet.show(context, userId: cm.userId),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    border: showDivider ? Border(bottom: BorderSide(color: c.divider)) : null,
                  ),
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
                          const SizedBox(width: 6),
                          Text(cm.pending ? 'sending…' : timeAgo(cm.createdAt),
                              style: tgStyle(12.5, color: c.hint)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      SelectableText(cm.body, style: tgStyle(15, color: c.text, height: 1.35)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
