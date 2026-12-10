import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/post_model.dart';
import '../../services/api_service.dart';
import '../../services/post_service.dart';
import '../../widgets/tg_widgets.dart';
import 'compose_post_screen.dart';
import 'post_card.dart';
import 'post_detail_screen.dart';

/// All posts with one #hashtag, newest first.
class TagFeedScreen extends StatefulWidget {
  final String tag; // lower-case, without '#'
  const TagFeedScreen({super.key, required this.tag});

  @override
  State<TagFeedScreen> createState() => _TagFeedScreenState();
}

class _TagFeedScreenState extends State<TagFeedScreen> {
  final _scroll = ScrollController();
  List<PostModel> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int? _beforeId;
  String? _error;

  late final PostService _svc = PostService(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _svc.feed(tag: widget.tag);
      if (!mounted) return;
      setState(() {
        _posts = page.posts;
        _hasMore = page.hasMore;
        _beforeId = page.beforeId;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  Future<void> _maybeLoadMore() async {
    if (_loadingMore || !_hasMore || _loading || _scroll.position.extentAfter > 600) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _svc.feed(tag: widget.tag, beforeId: _beforeId);
      if (!mounted) return;
      final seen = _posts.map((p) => p.id).toSet();
      setState(() {
        _posts = [..._posts, ...page.posts.where((p) => !seen.contains(p.id))];
        _hasMore = page.hasMore;
        _beforeId = page.beforeId;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _open(PostModel p) async {
    final result = await Navigator.of(context).push<PostDetailResult>(
      MaterialPageRoute(builder: (_) => PostDetailScreen(post: p)),
    );
    if (!mounted || result == null) return;
    setState(() {
      _posts = result.removed
          ? _posts.where((x) => x.id != p.id).toList()
          : [for (final x in _posts) x.id == p.id ? (result.post ?? x) : x];
    });
  }

  Future<void> _compose() async {
    final me = await context.read<ApiService>().me().catchError((_) => <String, dynamic>{});
    if (!mounted) return;
    final created = await Navigator.of(context).push<PostModel>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ComposePostScreen(defaultExam: (me['exam'] ?? '').toString(), initialText: '#${widget.tag} '),
    ));
    if (created != null && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        title: Text('#${widget.tag}'),
        actions: [IconButton(icon: const Icon(Icons.edit_square), tooltip: 'Post with this tag', onPressed: _compose)],
      ),
      body: RefreshIndicator(
        color: kPrimary,
        onRefresh: _load,
        child: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading && _posts.isEmpty) return const TgSkeletonList(count: 4);
    if (_error != null && _posts.isEmpty) {
      return ListView(children: [
        const SizedBox(height: 80),
        TgEmptyState(icon: Icons.cloud_off_outlined, title: "Couldn't load posts", message: _error,
            actionLabel: 'Try again', onAction: _load),
      ]);
    }
    if (_posts.isEmpty) {
      return ListView(children: [
        const SizedBox(height: 80),
        TgEmptyState(
          icon: Icons.tag,
          title: 'No posts with #${widget.tag} yet',
          message: 'Be the first to post with this tag.',
          actionLabel: 'Write a post',
          onAction: _compose,
        ),
      ]);
    }
    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 32),
      itemCount: _posts.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        if (i == _posts.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _loadingMore
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: kPrimary))
                  : const SizedBox(),
            ),
          );
        }
        final p = _posts[i];
        return PostCard(
          key: ValueKey(p.id),
          post: p,
          currentTag: widget.tag,
          onOpen: () => _open(p),
          onChanged: (np) => _posts[i] = np,
          onRemoved: () => setState(() => _posts = _posts.where((x) => x.id != p.id).toList()),
        );
      },
    );
  }
}
