import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/post_model.dart';
import '../../services/api_service.dart';
import '../../services/post_service.dart';
import '../../widgets/profile_button.dart';
import '../../widgets/tg_widgets.dart';
import 'compose_post_screen.dart';
import 'post_card.dart';
import 'post_detail_screen.dart';

/// Public Threads: anyone can post exam news, results, doubts, resources or anything study-related.
class ThreadsScreen extends StatefulWidget {
  const ThreadsScreen({super.key});

  @override
  State<ThreadsScreen> createState() => _ThreadsScreenState();
}

enum _Scope { myExam, everyone, mine }

class _ThreadsScreenState extends State<ThreadsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this)..addListener(_onTab);
  final _scroll = ScrollController();

  String _myExam = '';
  String _myName = '';
  String? _myAvatar;
  String _category = '';
  List<TrendingTag> _tags = [];

  List<PostModel> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int? _beforeId;
  String? _error;
  int _requestSeq = 0;

  _Scope get _scope => _Scope.values[_tabs.index];

  void _onExternalChange() {
    if (mounted) _reload();
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    PostService.changed.addListener(_onExternalChange);
    _init();
  }

  Future<void> _init() async {
    try {
      final me = await context.read<ApiService>().me();
      final av = (me['avatar_url'] ?? '').toString().trim();
      _myExam = (me['exam'] ?? '').toString();
      _myName = (me['name'] ?? '').toString();
      _myAvatar = av.isEmpty ? null : av;
    } catch (_) {}
    // Without an exam there's nothing to filter by, so start on Everyone.
    if (_myExam.isEmpty && mounted) _tabs.index = 1;
    _reload();
  }

  void _onTab() {
    if (_tabs.indexIsChanging) return;
    _reload(reset: true);
  }

  /// [reset] clears the list first (new tab or category); pull-to-refresh keeps it until new data arrives.
  Future<void> _reload({bool reset = false}) async {
    final seq = ++_requestSeq;
    setState(() {
      if (reset) _posts = [];
      _loading = true;
      _error = null;
    });
    try {
      _loadTags();
      final page = await _fetch();
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _posts = page.posts;
        _hasMore = page.hasMore;
        _beforeId = page.beforeId;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  Future<PostFeedPage> _fetch({int? beforeId}) => PostService(context.read<ApiService>()).feed(
        exam: _scope == _Scope.myExam ? _myExam : null,
        mine: _scope == _Scope.mine,
        category: _category,
        beforeId: beforeId,
      );

  Future<void> _maybeLoadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    if (_scroll.position.extentAfter > 600) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final page = await _fetch(beforeId: _beforeId);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        final seen = _posts.map((p) => p.id).toSet();
        _posts = [..._posts, ...page.posts.where((p) => !seen.contains(p.id))];
        _hasMore = page.hasMore;
        _beforeId = page.beforeId;
      });
    } catch (_) {
      // Keep what we have; scrolling again retries.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _compose() async {
    final created = await Navigator.of(context, rootNavigator: true).push<PostModel>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => ComposePostScreen(defaultExam: _myExam)),
    );
    if (created != null && mounted) {
      showTgSnack(context, 'Posted to Threads');
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  Future<void> _open(PostModel p) async {
    final result = await Navigator.of(context, rootNavigator: true).push<PostDetailResult>(
      MaterialPageRoute(builder: (_) => PostDetailScreen(post: p)),
    );
    if (!mounted || result == null) return;
    setState(() {
      _posts = result.removed
          ? _posts.where((x) => x.id != p.id).toList()
          : [for (final x in _posts) x.id == p.id ? (result.post ?? x) : x];
    });
  }

  void _remove(PostModel p) => setState(() => _posts = _posts.where((x) => x.id != p.id).toList());

  @override
  void dispose() {
    PostService.changed.removeListener(_onExternalChange);
    _tabs.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final bottomPad = 96 + MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        leading: const TgProfileButton(),
        leadingWidth: kProfileLeadingWidth,
        titleSpacing: 4,
        title: const Text('Threads'),
        actions: [
          IconButton(icon: const Icon(Icons.edit_square), tooltip: 'New post', onPressed: _compose),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: _myExam.isEmpty ? 'My exam' : _myExam),
            const Tab(text: 'Everyone'),
            const Tab(text: 'My posts'),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: kPrimary,
        onRefresh: _reload,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _categoryBar()),
            if (_tags.isNotEmpty && _scope != _Scope.mine) SliverToBoxAdapter(child: _tagBar()),
            if (_scope != _Scope.mine || _posts.isNotEmpty) SliverToBoxAdapter(child: _composerPrompt()),
            ..._content(bottomPad),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(double bottomPad) {
    if (_loading && _posts.isEmpty) {
      // hasScrollBody: true: the skeleton is a ListView, which can't report an intrinsic height.
      return [const SliverFillRemaining(child: TgSkeletonList(count: 4))];
    }
    if (_error != null && _posts.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: TgEmptyState(
            icon: Icons.cloud_off_outlined,
            title: "Couldn't load Threads",
            message: _error,
            actionLabel: 'Try again',
            onAction: _reload,
          ),
        ),
      ];
    }
    if (_posts.isEmpty) {
      final cat = _category.isEmpty ? null : postCategory(_category);
      final (title, message) = switch (_scope) {
        _Scope.mine => ('You haven\'t posted yet', 'Share an exam update, your result, a doubt or a useful resource.'),
        _Scope.myExam => (
            'No ${cat?.label.toLowerCase() ?? 'posts'} for $_myExam yet',
            'Be the first to post. Others preparing for $_myExam will see it here.'
          ),
        _Scope.everyone => ('No ${cat?.label.toLowerCase() ?? 'posts'} yet', 'Start the conversation with a post.'),
      };
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomPad),
            child: TgEmptyState(
              icon: Icons.forum_outlined,
              title: title,
              message: message,
              actionLabel: 'Write a post',
              onAction: _compose,
            ),
          ),
        ),
      ];
    }
    return [
      SliverList.separated(
        itemCount: _posts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final p = _posts[i];
          return PostCard(
            key: ValueKey(p.id),
            post: p,
            onOpen: () => _open(p),
            onChanged: (np) => _posts[i] = np,
            onRemoved: () => _remove(p),
          );
        },
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(0, 16, 0, bottomPad),
          child: Center(
            child: _loadingMore
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: kPrimary))
                : (!_hasMore ? Text("You're all caught up", style: tgStyle(13, color: context.tg.hint)) : const SizedBox()),
          ),
        ),
      ),
    ];
  }

  /// Trending hashtags (for your exam on the exam tab). Failures just hide the row.
  Future<void> _loadTags() async {
    try {
      final tags = await PostService(context.read<ApiService>())
          .trendingTags(exam: _scope == _Scope.myExam ? _myExam : null);
      if (mounted) setState(() => _tags = tags);
    } catch (_) {}
  }

  Widget _tagBar() {
    final c = context.tg;
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 0, 4, 6),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6, top: 6),
            child: Icon(Icons.trending_up, size: 18, color: c.sub),
          ),
          for (final t in _tags)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => openTagFeed(context, t.tag),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: kPrimary.withValues(alpha: c.isDark ? 0.18 : 0.08),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text('#${t.tag}', style: tgStyle(13, w: FontWeight.w600, color: kPrimary)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _categoryBar() {
    final c = context.tg;
    Widget chip(String id, String label, IconData? icon, Color color) {
      final sel = _category == id;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          selected: sel,
          showCheckmark: false,
          avatar: icon == null ? null : Icon(icon, size: 16, color: sel ? Colors.white : color),
          label: Text(label),
          labelStyle: tgStyle(13.5, w: FontWeight.w500, color: sel ? Colors.white : c.text),
          selectedColor: sel && id.isEmpty ? kPrimary : color,
          backgroundColor: c.surface,
          side: BorderSide(color: sel ? Colors.transparent : c.divider),
          shape: const StadiumBorder(),
          visualDensity: VisualDensity.compact,
          onSelected: (_) {
            if (_category == id) return;
            setState(() => _category = id);
            _reload(reset: true);
          },
        ),
      );
    }

    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
        children: [
          chip('', 'All', null, kPrimary),
          for (final cat in kPostCategories) chip(cat.id, cat.label, cat.icon, cat.color),
        ],
      ),
    );
  }

  Widget _composerPrompt() {
    final c = context.tg;
    final first = _myName.trim().split(' ').first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: c.surface,
        child: InkWell(
          onTap: _compose,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                TgAvatar(name: _myName.isEmpty ? 'Me' : _myName, imageUrl: _myAvatar, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: c.bg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: c.divider),
                    ),
                    child: Text(
                      first.isEmpty ? 'Share an update, result or doubt…' : 'What\'s on your mind, $first?',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tgStyle(14.5, color: c.hint),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(Icons.image_outlined, color: c.sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
