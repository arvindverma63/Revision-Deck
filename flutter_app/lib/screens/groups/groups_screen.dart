import 'package:dio/dio.dart' show Response;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../models/group_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../models/social_models.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/profile_button.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';
import '../../widgets/story_widgets.dart';
import 'group_chat_screen.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _chat = ChatService();
  List<GroupModel> _groups = [];
  List<StoryGroup> _stories = [];
  String _myName = 'Me';
  String? _myAvatarUrl;
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<ApiService>();
    try {
      await loadWithCache<Response>(
        api,
        showCached: () => mounted && _loading,
        load: (a) => a.get('/groups/list'),
        apply: (res, _) {
          if (!mounted) return;
          setState(() {
            _groups = (res.data['data'] as List).map((j) => GroupModel.fromJson(j)).toList();
            _error = null;
            _loading = false;
          });
        },
      );
      if (!mounted) return;
      _loadStories(api);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadStories(ApiService api) async {
    try {
      final results = await Future.wait([
        _chat.fetchStories(api),
        api.me().catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final stories = results[0] as List<StoryGroup>;
      final me = results[1] as Map<String, dynamic>;
      setState(() {
        _stories = stories;
        final name = (me['name'] ?? '').toString().trim();
        if (name.isNotEmpty) _myName = name;
        final av = (me['avatar_url'] ?? '').toString().trim();
        _myAvatarUrl = av.isEmpty ? null : av;
      });
    } catch (_) {}
  }

  Future<void> _addStory() async {
    final api = context.read<ApiService>();
    final ok = await postStoryFlow(context);
    if (ok && mounted) _loadStories(api);
  }

  Future<void> _openStory(int groupIndex) async {
    final api = context.read<ApiService>();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewerScreen(
          groups: _stories,
          initialGroupIndex: groupIndex,
          onChanged: () => _loadStories(api),
        ),
      ),
    );
    if (mounted) _loadStories(api);
  }

  Future<void> _createGroup() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => const _NewGroupSheet(),
    );
    if (created == true) {
      setState(() => _loading = true);
      _load();
    }
  }

  Future<void> _joinByCode() async {
    final raw = await promptTgText(
      context,
      title: 'Join group',
      hint: 'Paste invite link or code',
      capitalization: TextCapitalization.none,
    );
    if (raw == null || raw.isEmpty || !mounted) return;
    try {
      final group = await _chat.joinByInvite(context.read<ApiService>(), raw);
      if (!mounted) return;
      showTgSnack(context, 'Joined ${group.name}');
      _load();
      Navigator.push(context, MaterialPageRoute(builder: (_) => GroupChatScreen(group: group)))
          .then((_) => _load());
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  List<GroupModel> get _filtered {
    if (_query.isEmpty) return _groups;
    final q = _query.toLowerCase();
    return _groups
        .where((g) => g.name.toLowerCase().contains(q) || g.exam.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TgSearchAppBar(
        leading: const TgProfileButton(),
        title: 'Groups',
        hint: 'Search groups',
        onSearch: (q) => setState(() => _query = q.trim()),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_add_outlined),
            tooltip: 'Join with invite link',
            onPressed: _joinByCode,
          ),
        ],
      ),
      body: _loading
          ? const TgSkeletonList()
          : Column(
              children: [
                if (_error == null && _query.isEmpty)
                  StoriesStrip(
                    groups: _stories,
                    myName: _myName,
                    myAvatarUrl: _myAvatarUrl,
                    onAddStory: _addStory,
                    onOpenStory: _openStory,
                  ),
                Expanded(
                  child: RefreshIndicator(
                    color: kPrimary,
                    onRefresh: _load,
                    child: _buildBody(),
                  ),
                ),
              ],
            ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: (MediaQuery.paddingOf(context).bottom - MediaQuery.viewPaddingOf(context).bottom)
              .clamp(0.0, 120.0),
        ),
        child: FloatingActionButton(
          heroTag: 'fab-groups',
          onPressed: _createGroup,
          tooltip: 'New group',
          child: const Icon(Icons.edit),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load groups",
          message: _error,
          actionLabel: 'Try again',
          onAction: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    if (_groups.isEmpty) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.forum_outlined,
          title: 'No groups yet',
          message: 'Create a study group to chat, check in daily and keep a streak together.',
          actionLabel: 'New group',
          onAction: _createGroup,
        ),
      );
    }
    final items = _filtered;
    if (items.isEmpty) {
      return TgScrollFill(
        child: TgEmptyState(icon: Icons.search_off, title: 'No results', message: 'No groups match "$_query".'),
      );
    }
    return FadeSlideIn(
      child: ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: 92 + MediaQuery.paddingOf(context).bottom),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final g = items[i];
        final members = '${g.memberCount} ${g.memberCount == 1 ? 'member' : 'members'}';
        return TgListRow(
          leading: TgAvatar(name: g.name, imageUrl: g.avatarUrl),
          titleIcon: Icons.group,
          title: g.name,
          meta: g.lastAt != null ? timeAgo(g.lastAt!) : g.exam,
          metaColor: g.lastAt != null ? context.tg.hint : null,
          subtitle: g.lastPreview ?? '${g.exam.isNotEmpty ? '${g.exam} · ' : ''}$members · No messages yet',
          trailing: g.streak > 0
              ? TgBadge('${g.streak}', color: kWarning, icon: Icons.local_fire_department)
              : null,
          showDivider: i != items.length - 1,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => GroupChatScreen(group: g)),
          ).then((_) => _load()),
        );
      },
      ),
    );
  }
}

class _NewGroupSheet extends StatefulWidget {
  const _NewGroupSheet();

  @override
  State<_NewGroupSheet> createState() => _NewGroupSheetState();
}

class _NewGroupSheetState extends State<_NewGroupSheet> {
  final _name = TextEditingController();
  String _exam = 'GATE';
  bool _saving = false;
  String? _error;

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter a group name');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<ApiService>().post('/groups/create', {
        'name': _name.text.trim(),
        'exam': _exam,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = apiErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TgSheetHandle(),
              const SizedBox(height: 6),
              Text('New group', style: tgStyle(19, w: FontWeight.w500)),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  children: [
                    TextField(
                      controller: _name,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      style: tgStyle(16),
                      decoration: InputDecoration(labelText: 'Group name', errorText: _error),
                      onSubmitted: (_) => _create(),
                    ),
                    const SizedBox(height: 12),
                    TgPickerField(
                      label: 'Target exam',
                      value: _exam,
                      onTap: () async {
                        final v = await pickExam(context, _exam);
                        if (v != null) setState(() => _exam = v);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  TextButton(
                    onPressed: _saving ? null : _create,
                    child: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Create'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }
}
