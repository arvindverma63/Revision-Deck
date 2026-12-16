import 'dart:async';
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

  // Search + filters.
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _withImages = false;
  bool _top = false;

  List<PostModel> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int? _beforeId;
  int? _nextOffset;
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
      // Saved posts show instantly when the list is empty (and offline); the server's page replaces them.
      await loadWithCache<PostFeedPage>(
        context.read<ApiService>(),
        showCached: () => mounted && seq == _requestSeq && _posts.isEmpty,
        load: (a) => _fetch(api: a),
        apply: (page, fromCache) {
          if (!mounted || seq != _requestSeq) return;
          setState(() {
            _posts = page.posts;
            _hasMore = page.hasMore;
            _beforeId = page.beforeId;
            _nextOffset = page.nextOffset;
            _loading = fromCache; // keep the refresh indicator until the server answers
          });
        },
      );
      if (mounted && seq == _requestSeq && _loading) setState(() => _loading = false);
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  /// "#tag" searches that hashtag exactly; anything else is a text search over posts and author names.
  Future<PostFeedPage> _fetch({int? beforeId, int? offset, ApiService? api}) {
    final q = _query.trim();
    final isTag = q.startsWith('#') && !q.contains(' ');
    return PostService(api ?? context.read<ApiService>()).feed(
      exam: _scope == _Scope.myExam ? _myExam : null,
      mine: _scope == _Scope.mine,
      category: _category,
      tag: isTag ? q.substring(1) : null,
      query: isTag ? null : q,
      withImages: _withImages,
      top: _top,
      offset: offset,
      beforeId: _top ? null : beforeId,
    );
  }

  int get _activeFilters => (_category.isNotEmpty ? 1 : 0) + (_withImages ? 1 : 0) + (_top ? 1 : 0);
  bool get _filtering => _activeFilters > 0 || _query.trim().isNotEmpty;

  void _onSearchChanged(String v) {
    _debounce?.cancel();
    setState(() {}); // shows/hides the clear button
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted || v.trim() == _query.trim()) return;
      _query = v;
      _reload(reset: true);
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    if (_query.isEmpty) return setState(() {});
    _query = '';
    _reload(reset: true);
  }

  void _searchTag(String tag) {
    _debounce?.cancel();
    _search.text = '#$tag';
    _query = '#$tag';
    _reload(reset: true);
  }

  void _resetFilters() {
    setState(() {
      _category = '';
      _withImages = false;
      _top = false;
    });
    _reload(reset: true);
  }

  Future<void> _maybeLoadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    if (_scroll.position.extentAfter > 600) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final page = await _fetch(beforeId: _beforeId, offset: _nextOffset);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        final seen = _posts.map((p) => p.id).toSet();
        _posts = [..._posts, ...page.posts.where((p) => !seen.contains(p.id))];
        _hasMore = page.hasMore;
        _beforeId = page.beforeId;
        _nextOffset = page.nextOffset;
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
    _debounce?.cancel();
    _search.dispose();
    _tabs.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final bottomPad = 24 + MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        leading: const TgProfileButton(),
        leadingWidth: kProfileLeadingWidth,
        titleSpacing: 4,
        title: const Text('Threads'),
        shape: const Border(),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _compose,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Post'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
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
            SliverToBoxAdapter(child: _searchHeader()),
            if (!_filtering && (_scope != _Scope.mine || _posts.isNotEmpty))
              SliverToBoxAdapter(child: _composerPrompt()),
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
    if (_posts.isEmpty && _filtering) {
      final q = _query.trim();
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomPad),
            child: TgEmptyState(
              icon: Icons.search_off,
              title: q.isEmpty ? 'No posts match these filters' : 'No results for "$q"',
              message: 'Try other words, or clear the filters.',
              actionLabel: 'Clear search & filters',
              onAction: () {
                _search.clear();
                _query = '';
                _resetFilters();
              },
            ),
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
        separatorBuilder: (_, __) => const SizedBox(height: 12),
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

  /// Search field + filter button, then the active filters as removable chips (only when set).
  Widget _searchHeader() {
    final c = context.tg;
    final n = _activeFilters;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.divider, width: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _search,
                    onChanged: _onSearchChanged,
                    onSubmitted: (v) {
                      _debounce?.cancel();
                      _query = v;
                      _reload(reset: true);
                    },
                    textInputAction: TextInputAction.search,
                    style: tgStyle(15),
                    decoration: InputDecoration(
                      hintText: 'Search posts, people or #tags',
                      hintStyle: tgStyle(14.5, color: c.hint),
                      prefixIcon: Icon(Icons.search, size: 21, color: c.hint),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: Icon(Icons.cancel, size: 18, color: c.hint),
                              tooltip: 'Clear search',
                              onPressed: _clearSearch,
                            ),
                      filled: true,
                      fillColor: c.bg,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kPrimary, width: 1.4)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 42,
                child: OutlinedButton.icon(
                  onPressed: _openFilters,
                  icon: Badge(
                    isLabelVisible: n > 0,
                    label: Text('$n'),
                    backgroundColor: kPrimary,
                    child: Icon(Icons.tune, size: 19, color: n > 0 ? kPrimary : c.sub),
                  ),
                  label: Text('Filter', style: tgStyle(14, w: FontWeight.w600, color: n > 0 ? kPrimary : c.text)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    side: BorderSide(color: n > 0 ? kPrimary : c.divider),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
          if (n > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_top) _activeChip('Top this month', () => setState(() => _top = false)),
                if (_category.isNotEmpty)
                  _activeChip(postCategory(_category).label, () => setState(() => _category = '')),
                if (_withImages) _activeChip('With photos', () => setState(() => _withImages = false)),
                TextButton(
                  onPressed: _resetFilters,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: tgStyle(13, w: FontWeight.w600),
                  ),
                  child: const Text('Clear all'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _activeChip(String label, VoidCallback onRemove) {
    final c = context.tg;
    return InputChip(
      label: Text(label),
      labelStyle: tgStyle(12.5, w: FontWeight.w600, color: kPrimary),
      backgroundColor: kPrimary.withValues(alpha: c.isDark ? 0.18 : 0.08),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      deleteIcon: const Icon(Icons.close, size: 15, color: kPrimary),
      onDeleted: () {
        onRemove();
        _reload(reset: true);
      },
    );
  }

  /// Bottom sheet with sort, category, photos-only and trending hashtags. Applies on "Show results".
  Future<void> _openFilters() async {
    FocusScope.of(context).unfocus();
    var top = _top, category = _category, images = _withImages;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.tg.surface,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final c = ctx.tg;
        Widget label(String t) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Text(t.toUpperCase(),
                  style: tgStyle(12, w: FontWeight.w600, color: c.sub).copyWith(letterSpacing: 0.8)),
            );
        Widget option(String text, bool on, VoidCallback onTap, {IconData? icon, Color? color}) => ChoiceChip(
              selected: on,
              showCheckmark: false,
              avatar: icon == null ? null : Icon(icon, size: 16, color: on ? kPrimary : (color ?? c.sub)),
              label: Text(text),
              labelStyle: tgStyle(13.5, w: FontWeight.w500, color: on ? kPrimary : c.text),
              selectedColor: kPrimary.withValues(alpha: 0.12),
              backgroundColor: c.surface,
              side: BorderSide(color: on ? kPrimary : c.divider),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              onSelected: (_) => setSheet(onTap),
            );
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
                    child: Row(
                      children: [
                        Expanded(child: Text('Filter posts', style: tgStyle(18, w: FontWeight.w600))),
                        TextButton(
                          onPressed: () => setSheet(() {
                            top = false;
                            category = '';
                            images = false;
                          }),
                          child: const Text('Reset'),
                        ),
                      ],
                    ),
                  ),
                  label('Sort by'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      option('Newest', !top, () => top = false, icon: Icons.schedule),
                      option('Top this month', top, () => top = true, icon: Icons.trending_up),
                    ]),
                  ),
                  label('Category'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      option('All', category.isEmpty, () => category = ''),
                      for (final cat in kPostCategories)
                        option(cat.label, category == cat.id, () => category = cat.id, icon: cat.icon, color: cat.color),
                    ]),
                  ),
                  label('Content'),
                  SwitchListTile(
                    value: images,
                    onChanged: (v) => setSheet(() => images = v),
                    activeThumbColor: kPrimary,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    title: Text('Only posts with photos', style: tgStyle(15)),
                  ),
                  if (_tags.isNotEmpty && _scope != _Scope.mine) ...[
                    label('Trending hashtags'),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final t in _tags)
                          ActionChip(
                            label: Text('#${t.tag}'),
                            labelStyle: tgStyle(13, w: FontWeight.w600, color: kPrimary),
                            backgroundColor: kPrimary.withValues(alpha: c.isDark ? 0.18 : 0.08),
                            side: BorderSide.none,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            onPressed: () {
                              Navigator.pop(ctx);
                              _searchTag(t.tag);
                            },
                          ),
                      ]),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: kPrimary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          textStyle: tgStyle(15, w: FontWeight.w600),
                        ),
                        child: const Text('Show results'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
    if (applied != true || !mounted) return;
    if (top == _top && category == _category && images == _withImages) return;
    setState(() {
      _top = top;
      _category = category;
      _withImages = images;
    });
    _reload(reset: true);
  }

  Widget _composerPrompt() {
    final c = context.tg;
    final first = _myName.trim().split(' ').first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.divider)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _compose,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                TgAvatar(name: _myName.isEmpty ? 'Me' : _myName, imageUrl: _myAvatar, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        first.isEmpty ? 'Start a thread' : 'What\'s on your mind, $first?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tgStyle(15, w: FontWeight.w600, color: c.text),
                      ),
                      const SizedBox(height: 2),
                      Text('Share an update, result, doubt or resource',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(13, color: c.sub)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: kPrimary.withValues(alpha: c.isDark ? 0.2 : 0.09),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.add_photo_alternate_outlined, color: kPrimary, size: 21),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
