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
        child: FloatingActionButton.extended(
          heroTag: 'fab-groups',
          onPressed: _createGroup,
          tooltip: 'New group',
          icon: const Icon(Icons.group_add_rounded),
          label: const Text('New group'),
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
    final c = context.tg;
    return FadeSlideIn(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (_query.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.group_add_rounded,
                    title: 'New group',
                    subtitle: 'Study with friends',
                    colors: const [Color(0xFF60A5FA), kPrimary],
                    onTap: _createGroup,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.link_rounded,
                    title: 'Join with link',
                    subtitle: 'Paste an invite',
                    colors: const [Color(0xFF34D399), Color(0xFF059669)],
                    onTap: _joinByCode,
                  ),
                ),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Row(children: [
              Text(_query.isEmpty ? 'YOUR GROUPS' : 'RESULTS',
                  style: tgStyle(12.5, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: kPrimary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                child: Text('${items.length}', style: tgStyle(11.5, w: FontWeight.w700, color: kPrimary)),
              ),
            ]),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.divider),
              boxShadow: c.isDark
                  ? null
                  : [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.04), blurRadius: 14, offset: const Offset(0, 4))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (var i = 0; i < items.length; i++)
                _GroupTile(
                  group: items[i],
                  showDivider: i != items.length - 1,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => GroupChatScreen(group: items[i])),
                  ).then((_) => _load()),
                ),
            ]),
          ),
          if (_query.isEmpty && _groups.length < 3)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 14, 12, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [kPrimary.withValues(alpha: 0.08), kWarning.withValues(alpha: 0.08)]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: kPrimary.withValues(alpha: 0.15)),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.tips_and_updates_outlined, color: kPrimary, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Study better together', style: tgStyle(14.5, w: FontWeight.w700, color: c.text)),
                    const SizedBox(height: 3),
                    Text(
                      'Open a group and share its invite link. Members chat, run polls and quiz battles, '
                      'and keep a group streak when everyone checks in.',
                      style: tgStyle(12.5, color: c.sub, height: 1.4),
                    ),
                  ]),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;
  const _QuickAction({required this.icon, required this.title, required this.subtitle, required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: c.divider)),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: Colors.white, size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(14, w: FontWeight.w700, color: c.text)),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(11.5, color: c.sub)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  final GroupModel group;
  final bool showDivider;
  final VoidCallback onTap;
  const _GroupTile({required this.group, required this.showDivider, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final g = group;
    final members = '${g.memberCount} ${g.memberCount == 1 ? 'member' : 'members'}';
    final preview = g.lastPreview;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Row(children: [
          TgAvatar(name: g.name, imageUrl: g.avatarUrl, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(0, 13, 14, 13),
              decoration: BoxDecoration(
                border: showDivider ? Border(bottom: BorderSide(color: c.divider, width: 0.7)) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                  ),
                  if (g.streak > 0) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.local_fire_department_rounded, size: 16, color: kWarning),
                    Text('${g.streak}', style: tgStyle(12.5, w: FontWeight.w700, color: kWarning)),
                  ],
                  const Spacer(),
                  Text(g.lastAt != null ? timeAgo(g.lastAt!) : '', style: tgStyle(11.5, color: c.hint)),
                ]),
                const SizedBox(height: 3),
                Text(
                  preview ?? 'No messages yet · say hi 👋',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tgStyle(13.5, color: preview == null ? c.hint : c.sub),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  if (g.exam.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: kPrimary.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(g.exam, style: tgStyle(11, w: FontWeight.w700, color: kPrimary, letterSpacing: 0.3)),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Icon(Icons.people_alt_outlined, size: 14, color: c.hint),
                  const SizedBox(width: 4),
                  Text(members, style: tgStyle(11.5, color: c.hint)),
                ]),
              ]),
            ),
          ),
        ]),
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
