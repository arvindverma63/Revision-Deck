import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_theme.dart';
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../../services/chat_service.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/animations.dart';
import '../../widgets/tg_widgets.dart';
import 'direct_chat_screen.dart';

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Telegram-style public aspirant search page opened from the Partners Search button.
class PartnerSearchScreen extends StatefulWidget {
  const PartnerSearchScreen({super.key});

  @override
  State<PartnerSearchScreen> createState() => _PartnerSearchScreenState();
}

class _PartnerSearchScreenState extends State<PartnerSearchScreen> {
  final _ctrl = TextEditingController();
  final _chat = ChatService();
  final Set<String> _busyIds = {};

  List<PartnerSearchResult> _results = [];
  bool _loading = true;
  bool _sameFieldOnly = false;
  bool _changed = false;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _chat.searchPublicPartners(
        context.read<ApiService>(),
        query: _ctrl.text,
      );
      if (!mounted) return;
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _loading = false;
      });
    }
  }

  void _updateMatch(String userId, String status, {String direction = 'outgoing'}) {
    _changed = true;
    setState(() {
      _results = _results.map((r) {
        if (r.user.id != userId) return r;
        return (
          user: r.user,
          score: r.score,
          sameField: r.sameField,
          matchStatus: status,
          matchDirection: direction,
        );
      }).toList();
    });
  }

  Future<void> _connect(UserModel u) async {
    setState(() => _busyIds.add(u.id));
    try {
      final status = await _chat.requestMatch(context.read<ApiService>(), u.id);
      if (!mounted) return;
      _updateMatch(u.id, status, direction: 'outgoing');
      final name = u.name.isNotEmpty ? u.name : 'aspirant';
      showTgSnack(
        context,
        status == 'accepted' ? 'Connected with $name!' : 'Request sent to $name',
      );
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busyIds.remove(u.id));
    }
  }

  Future<void> _accept(UserModel u) async {
    setState(() => _busyIds.add(u.id));
    try {
      final status = await _chat.respondToMatch(
        context.read<ApiService>(),
        userId: u.id,
        action: 'accept',
      );
      if (!mounted) return;
      _updateMatch(u.id, status, direction: 'incoming');
      showTgSnack(context, 'Connected with ${u.name.isNotEmpty ? u.name : 'aspirant'}!');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busyIds.remove(u.id));
    }
  }

  Future<void> _openDm(UserModel u) async {
    _changed = true;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DirectChatScreen(peer: u)),
    );
  }

  void _showProfile(PartnerSearchResult item) {
    final u = item.user;
    final isIncoming = item.matchStatus == 'pending' && item.matchDirection == 'incoming';
    final isSent = item.matchStatus == 'pending' && item.matchDirection != 'incoming';
    final isConnected = item.matchStatus == 'accepted';

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TgSheetHandle(),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      Center(
                        child: TgAvatar(
                          name: u.name.isNotEmpty ? u.name : '?',
                          size: 80,
                          imageUrl: u.avatarUrl,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        u.name.isNotEmpty ? u.name : 'Student',
                        textAlign: TextAlign.center,
                        style: tgStyle(20, w: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (u.exam.isNotEmpty) u.exam,
                          if (u.targetYear != null) '${u.targetYear}',
                          if ((u.city ?? '').isNotEmpty) u.city!,
                        ].join(' · '),
                        textAlign: TextAlign.center,
                        style: tgStyle(14, color: context.tg.sub),
                      ),
                      const SizedBox(height: 12),
                      if (u.exam.isNotEmpty)
                        TgSettingsRow(icon: Icons.school_outlined, title: u.exam, subtitle: 'Exam'),
                      if (u.targetYear != null)
                        TgSettingsRow(icon: Icons.event_outlined, title: '${u.targetYear}', subtitle: 'Target year'),
                      if ((u.city ?? '').isNotEmpty)
                        TgSettingsRow(icon: Icons.location_on_outlined, title: u.city!, subtitle: 'City'),
                      TgSettingsRow(icon: Icons.trending_up, title: _cap(u.level), subtitle: 'Level'),
                      if (u.studyTime != null)
                        TgSettingsRow(icon: Icons.schedule, title: _cap(u.studyTime!), subtitle: 'Studies in the'),
                      if (u.studyStyle != null)
                        TgSettingsRow(
                          icon: Icons.record_voice_over_outlined,
                          title: u.studyStyle == 'silent' ? 'Silent study' : 'Group discussion',
                          subtitle: 'Study style',
                          showDivider: false,
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openDm(u);
                        },
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: const Text('Message'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: (isSent || isConnected)
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                if (isIncoming) {
                                  _accept(u);
                                } else {
                                  _connect(u);
                                }
                              },
                        child: Text(
                          isConnected
                              ? 'Connected'
                              : (isIncoming ? 'Accept' : (isSent ? 'Request sent' : 'Connect')),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final visible = _sameFieldOnly
        ? _results.where((r) => r.sameField).toList()
        : _results;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          titleSpacing: 0,
          title: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Container(
              height: context.density.s(42),
              decoration: BoxDecoration(
                color: c.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.divider),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  Icon(Icons.search, size: 20, color: c.hint),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      autofocus: true,
                      cursorColor: kPrimary,
                      textInputAction: TextInputAction.search,
                      style: tgStyle(15.5, color: c.text),
                      decoration: InputDecoration(
                        hintText: 'Search by name, exam or city',
                        hintStyle: tgStyle(15.5, color: c.hint),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: (_) {
                        setState(() {});
                        _debounce?.cancel();
                        _debounce = Timer(const Duration(milliseconds: 280), _search);
                      },
                    ),
                  ),
                  if (_ctrl.text.isNotEmpty)
                    IconButton(
                      icon: Icon(Icons.cancel, size: 18, color: c.hint),
                      tooltip: 'Clear',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        _ctrl.clear();
                        setState(() {});
                        _search();
                      },
                    )
                  else
                    const SizedBox(width: 10),
                ],
              ),
            ),
          ),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: c.surface,
              padding: EdgeInsets.fromLTRB(14, context.density.s(10), 14, context.density.s(10)),
              child: Row(
                children: [
                  _FilterPill(
                    label: 'All',
                    selected: !_sameFieldOnly,
                    onTap: () => setState(() => _sameFieldOnly = false),
                  ),
                  const SizedBox(width: 8),
                  _FilterPill(
                    label: 'My field',
                    icon: Icons.school_outlined,
                    selected: _sameFieldOnly,
                    onTap: () => setState(() => _sameFieldOnly = true),
                  ),
                  const Spacer(),
                  if (!_loading && _error == null)
                    Text(
                      '${visible.length} ${visible.length == 1 ? 'aspirant' : 'aspirants'}',
                      style: tgStyle(13, w: FontWeight.w500, color: c.sub),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: c.divider),
            Expanded(child: _buildBody(visible)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(List<PartnerSearchResult> visible) {
    if (_loading) return const TgSkeletonList(count: 6);
    if (_error != null) {
      return TgEmptyState(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't search partners",
        message: _error,
        actionLabel: 'Try again',
        onAction: _search,
      );
    }
    if (visible.isEmpty) {
      return TgEmptyState(
        icon: Icons.person_search_outlined,
        title: _ctrl.text.trim().isEmpty ? 'No public aspirants found' : 'No matches found',
        message: _sameFieldOnly
            ? 'No public aspirants match your field right now. Try "All public".'
            : 'Only users with Public profile enabled appear in search.',
      );
    }

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(12, context.density.s(10), 12, 24),
      itemCount: visible.length,
      itemBuilder: (_, i) {
        final item = visible[i];
        return FadeSlideIn(
          delay: Duration(milliseconds: 25 * (i < 8 ? i : 8)),
          child: _PartnerCard(
            item: item,
            busy: _busyIds.contains(item.user.id),
            onOpen: () => _showProfile(item),
            onMessage: () => _openDm(item.user),
            onConnect: () => _connect(item.user),
            onAccept: () => _accept(item.user),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }
}

/// One search result: the full name gets its own line (wraps to 2 lines), details below,
/// then tags on the left and actions on the right.
class _PartnerCard extends StatelessWidget {
  final PartnerSearchResult item;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onMessage;
  final VoidCallback onConnect;
  final VoidCallback onAccept;

  const _PartnerCard({
    required this.item,
    required this.busy,
    required this.onOpen,
    required this.onMessage,
    required this.onConnect,
    required this.onAccept,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final d = context.density;
    final u = item.user;
    final name = u.name.trim().isNotEmpty ? u.name.trim() : 'Student';
    final isIncoming = item.matchStatus == 'pending' && item.matchDirection == 'incoming';
    final isSent = item.matchStatus == 'pending' && item.matchDirection != 'incoming';
    final isConnected = item.matchStatus == 'accepted';

    final details = [
      if (u.exam.isNotEmpty) u.exam,
      if ((u.city ?? '').isNotEmpty) u.city!,
      if (u.level.isNotEmpty) _cap(u.level),
    ].join(' · ');

    final tags = <Widget>[
      if (item.sameField) const _Tag('Same field', icon: Icons.check_circle, color: kPrimary),
      if (u.targetYear != null) _Tag('Target ${u.targetYear}', icon: Icons.flag_outlined),
      if ((u.studyTime ?? '').isNotEmpty) _Tag('${_cap(u.studyTime!)} study', icon: Icons.schedule),
    ];

    Widget action;
    if (isConnected) {
      action = const _Tag('Connected', icon: Icons.how_to_reg, color: kSuccess);
    } else if (isSent) {
      action = const _Tag('Request sent', icon: Icons.schedule_send_outlined);
    } else {
      action = FilledButton(
        onPressed: busy ? null : (isIncoming ? onAccept : onConnect),
        style: FilledButton.styleFrom(
          minimumSize: Size(0, d.s(36)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: tgStyle(13.5, w: FontWeight.w600),
        ),
        child: busy
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Text(isIncoming ? 'Accept' : 'Connect'),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: d.s(8)),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: EdgeInsets.all(d.s(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TgAvatar(name: name, imageUrl: u.avatarUrl, size: d.s(48)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(text: name),
                              if (u.isPro)
                                const WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: 6),
                                    child: ProBadge(size: 9),
                                  ),
                                ),
                            ]),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tgStyle(16, w: FontWeight.w600, color: c.text, height: 1.25),
                          ),
                          if (details.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              details,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: tgStyle(13.5, color: c.sub, height: 1.3),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: d.s(10)),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(spacing: 6, runSpacing: 6, children: tags),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      onPressed: onMessage,
                      tooltip: 'Message',
                      icon: const Icon(Icons.chat_bubble_outline, size: 18, color: kPrimary),
                      style: IconButton.styleFrom(
                        minimumSize: Size(d.s(36), d.s(36)),
                        side: BorderSide(color: c.divider),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    action,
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

class _Tag extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? color;

  const _Tag(this.label, {this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final fg = color ?? c.sub;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (color ?? c.sub).withValues(alpha: c.isDark ? 0.18 : 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(label, style: tgStyle(12, w: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({required this.label, required this.selected, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final fg = selected ? Colors.white : c.text;
    return Material(
      color: selected ? kPrimary : c.surface,
      shape: StadiumBorder(side: BorderSide(color: selected ? kPrimary : c.divider)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 5),
              ],
              Text(label, style: tgStyle(13.5, w: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}
