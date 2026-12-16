import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../widgets/cached_image.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/post_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../models/social_models.dart' show kUrlRegex;
import '../../services/api_service.dart';
import '../../services/post_service.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/user_profile_sheet.dart';
import '../groups/group_info_screen.dart' show openChatLink;
import 'tag_feed_screen.dart';

/// One post in the Threads feed (and at the top of the post screen).
class PostCard extends StatefulWidget {
  final PostModel post;
  final bool expanded; // full text, no "Show more", used on the post screen
  final VoidCallback? onOpen; // open the post / comments
  final ValueChanged<PostModel>? onChanged; // like count etc. changed
  final VoidCallback? onRemoved; // deleted or reported, so drop it from the list

  final String? currentTag; // on a hashtag's feed, that tag isn't a link

  const PostCard({
    super.key,
    required this.post,
    this.expanded = false,
    this.onOpen,
    this.onChanged,
    this.onRemoved,
    this.currentTag,
  });

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> with SingleTickerProviderStateMixin {
  late PostModel _post = widget.post;
  bool _showAll = false;
  bool _liking = false;
  late final AnimationController _pop =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260), lowerBound: 0.8, upperBound: 1)
        ..value = 1;

  @override
  void didUpdateWidget(PostCard old) {
    super.didUpdateWidget(old);
    if (old.post != widget.post) _post = widget.post;
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    HapticFeedback.selectionClick();
    final want = !_post.liked;
    final before = _post;
    setState(() {
      _liking = true;
      _post = _post.copyWith(liked: want, likeCount: (_post.likeCount + (want ? 1 : -1)).clamp(0, 1 << 30));
    });
    if (want) _pop.forward(from: 0.8);
    widget.onChanged?.call(_post);
    try {
      final (liked, count) = await PostService(context.read<ApiService>()).setLiked(_post.id, want);
      if (!mounted) return;
      setState(() => _post = _post.copyWith(liked: liked, likeCount: count));
      widget.onChanged?.call(_post);
    } catch (e) {
      if (!mounted) return;
      setState(() => _post = before);
      widget.onChanged?.call(before);
      showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _boost() async {
    if (!isProUser) {
      showProSheet(context, reason: 'Boosting pins your post to the top of Threads for 24 hours. Pro includes 3 boosts a month.');
      return;
    }
    try {
      final res = await context.read<ApiService>().post('/posts/boost', {'post_id': _post.id});
      if (!mounted) return;
      setState(() => _post = _post.copyWith(isBoosted: true));
      showTgSnack(context, 'Boosted for 24 hours · ${res.data['data']['boosts_left']} boosts left this month');
    } catch (e) {
      if (mounted && !await handleProError(context, e) && mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  void _menu() {
    final svc = PostService(context.read<ApiService>());
    showTgActions(context, title: 'Post', actions: [
      if (_post.body.isNotEmpty)
        TgAction(Icons.copy_outlined, 'Copy text', () async {
          await Clipboard.setData(ClipboardData(text: _post.body));
          if (mounted) showTgSnack(context, 'Copied');
        }),
      if (!_post.isMine)
        TgAction(Icons.person_outline, 'View ${_post.userName.split(' ').first}\'s profile',
            () => UserProfileSheet.show(context, userId: _post.userId)),
      if (_post.isMine && !_post.isBoosted)
        TgAction(Icons.rocket_launch_outlined, isProUser ? 'Boost to top for 24h' : 'Boost to top for 24h  (Pro)', _boost),
      if (_post.isMine)
        TgAction(Icons.delete_outline, 'Delete post', () async {
          final ok = await confirmTg(context,
              title: 'Delete post?', message: 'It will be removed from Threads for everyone.', confirmLabel: 'Delete', danger: true);
          if (!ok || !mounted) return;
          try {
            await svc.deletePost(_post.id);
            if (!mounted) return;
            showTgSnack(context, 'Post deleted');
            widget.onRemoved?.call();
          } catch (e) {
            if (mounted) showTgSnack(context, apiErrorMessage(e));
          }
        }, danger: true)
      else
        TgAction(Icons.flag_outlined, 'Report post', () async {
          final reason = await pickReportReason(context);
          if (reason == null || !mounted) return;
          try {
            await svc.report(postId: _post.id, reason: reason);
            if (!mounted) return;
            showTgSnack(context, "Thanks for reporting. You won't see this post again.");
            widget.onRemoved?.call();
          } catch (e) {
            if (mounted) showTgSnack(context, apiErrorMessage(e));
          }
        }, danger: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final p = _post;
    final cat = postCategory(p.category);
    final long = !widget.expanded && !_showAll && (p.body.length > 320 || '\n'.allMatches(p.body).length > 6);

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TgAvatar(
          name: p.userName,
          imageUrl: p.userAvatar,
          size: 42,
          onTap: p.isMine ? null : () => UserProfileSheet.show(context, userId: p.userId),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(p.userName,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(15, w: FontWeight.w700, color: c.text)),
                  ),
                  if (p.userIsPro) ...[const SizedBox(width: 6), const ProBadge(size: 9.5)],
                  if (p.isMine) ...[
                    const SizedBox(width: 6),
                    Text('· You', style: tgStyle(13, color: c.hint)),
                  ],
                ],
              ),
              const SizedBox(height: 1),
              if (p.isBoosted)
                Padding(
                  padding: const EdgeInsets.only(bottom: 1),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.rocket_launch_rounded, size: 12.5, color: kProGold),
                    const SizedBox(width: 3),
                    Text('Boosted', style: tgStyle(12, w: FontWeight.w700, color: kProGold)),
                  ]),
                ),
              Text(
                [if (p.exam.isNotEmpty) p.exam, timeAgo(p.createdAt) == 'now' ? 'just now' : '${timeAgo(p.createdAt)} ago']
                    .join(' · '),
                style: tgStyle(12.5, w: FontWeight.w500, color: c.sub),
              ),
            ],
          ),
        ),
        _CategoryChip(cat),
        SizedBox(
          width: 34,
          height: 34,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 20,
            tooltip: 'More',
            icon: Icon(Icons.more_vert, color: c.hint),
            onPressed: _menu,
          ),
        ),
      ],
    );

    final textStyle = tgStyle(15, color: c.text, height: 1.5);
    // In lists the post is a rounded card; on the post screen it sits flush.
    final card = !widget.expanded;
    final radius = BorderRadius.circular(card ? 18 : 0);
    return Container(
      margin: card ? const EdgeInsets.symmetric(horizontal: 12) : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: radius,
        border: card ? Border.all(color: c.divider) : null,
        boxShadow: card && !c.isDark
            ? [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 3))]
            : null,
      ),
      child: Material(
      color: Colors.transparent,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              if (p.body.isNotEmpty) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text.rich(
                    threadRichText(context, p.body, textStyle, currentTag: widget.currentTag),
                    maxLines: long ? 6 : null,
                    overflow: long ? TextOverflow.fade : TextOverflow.visible,
                  ),
                ),
                if (long)
                  GestureDetector(
                    onTap: () => setState(() => _showAll = true),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Show more', style: tgStyle(14.5, w: FontWeight.w600, color: kPrimary)),
                    ),
                  ),
              ],
              if (p.imageUrl != null) ...[
                const SizedBox(height: 10),
                Padding(padding: const EdgeInsets.only(right: 8), child: PostImage(url: p.imageUrl!)),
              ],
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Divider(height: 1, color: c.divider),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  _ActionButton(
                    icon: ScaleTransition(
                      scale: _pop,
                      child: Icon(p.liked ? Icons.favorite : Icons.favorite_border,
                          size: 21, color: p.liked ? const Color(0xFFE5484D) : c.sub),
                    ),
                    label: p.likeCount > 0 ? '${p.likeCount}' : 'Like',
                    color: p.liked ? const Color(0xFFE5484D) : c.sub,
                    onTap: _toggleLike,
                    semantics: p.liked ? 'Unlike' : 'Like',
                  ),
                  _ActionButton(
                    icon: Icon(Icons.mode_comment_outlined, size: 20, color: c.sub),
                    label: p.commentCount > 0 ? '${p.commentCount}' : 'Comment',
                    color: c.sub,
                    onTap: widget.onOpen,
                    semantics: 'Comments',
                  ),
                  const Spacer(),
                  if (p.body.isNotEmpty)
                    IconButton(
                      tooltip: 'Copy text',
                      iconSize: 19,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.content_copy_rounded, color: c.hint),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: p.body));
                        if (context.mounted) showTgSnack(context, 'Copied');
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

}

/// Post / comment text with tappable links and #hashtags (a hashtag opens its feed).
/// [currentTag] is left plain so a tag's own feed doesn't link to itself.
TextSpan threadRichText(BuildContext context, String text, TextStyle style, {String? currentTag}) {
  final hits = <(int, int, String, bool)>[]; // start, end, text, isTag
  for (final m in kUrlRegex.allMatches(text)) {
    hits.add((m.start, m.end, m.group(0)!, false));
  }
  for (final m in kHashtagRegex.allMatches(text)) {
    final insideUrl = hits.any((h) => !h.$4 && m.start >= h.$1 && m.start < h.$2);
    if (!insideUrl) hits.add((m.start, m.end, m.group(0)!, true));
  }
  if (hits.isEmpty) return TextSpan(text: text, style: style);
  hits.sort((a, b) => a.$1.compareTo(b.$1));

  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final (start, end, value, isTag) in hits) {
    if (start < cursor) continue;
    if (start > cursor) spans.add(TextSpan(text: text.substring(cursor, start)));
    final tag = isTag ? value.substring(1).toLowerCase() : '';
    if (isTag && tag == currentTag) {
      spans.add(TextSpan(text: value, style: style.copyWith(color: kPrimary, fontWeight: FontWeight.w600)));
    } else {
      spans.add(TextSpan(
        text: value,
        style: style.copyWith(color: kPrimary, fontWeight: isTag ? FontWeight.w600 : null),
        recognizer: TapGestureRecognizer()
          ..onTap = isTag ? () => openTagFeed(context, tag) : () => openChatLink(context, value),
      ));
    }
    cursor = end;
  }
  if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
  return TextSpan(style: style, children: spans);
}

void openTagFeed(BuildContext context, String tag) {
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => TagFeedScreen(tag: tag)));
}

class _CategoryChip extends StatelessWidget {
  final PostCategory cat;
  const _CategoryChip(this.cat);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 2, left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cat.color.withValues(alpha: context.tg.isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(cat.icon, size: 13, color: cat.color),
          const SizedBox(width: 4),
          Text(cat.label, style: tgStyle(12, w: FontWeight.w600, color: cat.color)),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final String semantics;
  const _ActionButton({required this.icon, required this.label, required this.color, this.onTap, required this.semantics});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
          child: Row(
            children: [
              icon,
              const SizedBox(width: 6),
              Text(label, style: tgStyle(14, w: FontWeight.w500, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded post photo; tap to view full screen with pinch-zoom.
class PostImage extends StatelessWidget {
  final String url;
  final double maxHeight;
  const PostImage({super.key, required this.url, this.maxHeight = 380});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        barrierColor: Colors.black,
        useSafeArea: false,
        builder: (ctx) => Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(maxScale: 5, child: Center(child: cachedImage(url, fit: BoxFit.contain))),
            ),
            SafeArea(
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                tooltip: 'Close',
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight, minHeight: 120, minWidth: double.infinity),
          child: cachedImage(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (_, child, progress) =>
                progress == null ? child : Container(height: 220, color: c.divider.withValues(alpha: 0.5)),
            errorBuilder: (_, __, ___) => Container(
              height: 160,
              color: c.divider.withValues(alpha: 0.5),
              child: Icon(Icons.broken_image_outlined, color: c.hint),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks why something is being reported. Returns the backend reason id, or null.
Future<String?> pickReportReason(BuildContext context) async {
  String? picked;
  await showTgActions(context, title: 'Why are you reporting this?', actions: [
    TgAction(Icons.block, 'Spam or advertising', () => picked = 'spam'),
    TgAction(Icons.sentiment_very_dissatisfied_outlined, 'Abuse or harassment', () => picked = 'abuse'),
    TgAction(Icons.report_gmailerrorred_outlined, 'False or misleading', () => picked = 'misleading'),
    TgAction(Icons.not_interested, 'Not about studies', () => picked = 'off_topic'),
    TgAction(Icons.more_horiz, 'Something else', () => picked = 'other'),
  ]);
  return picked;
}
