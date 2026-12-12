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
          title: TextField(
            controller: _ctrl,
            autofocus: true,
            cursorColor: kPrimary,
            style: tgStyle(17, color: context.tg.text),
            decoration: InputDecoration(
              hintText: 'Search name, exam or city...',
              hintStyle: tgStyle(17, color: context.tg.hint),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.zero,
            ),
            onChanged: (_) {
              setState(() {});
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 280), _search);
            },
          ),
          actions: [
            if (_ctrl.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Clear',
                onPressed: () {
                  _ctrl.clear();
                  _search();
                },
              ),
          ],
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: c.surface,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  _FilterPill(
                    label: 'All public',
                    selected: !_sameFieldOnly,
                    onTap: () => setState(() => _sameFieldOnly = false),
                  ),
                  const SizedBox(width: 8),
                  _FilterPill(
                    label: 'Same field first',
                    selected: _sameFieldOnly,
                    onTap: () => setState(() => _sameFieldOnly = true),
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
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: visible.length,
      itemBuilder: (_, i) {
        final item = visible[i];
        final u = item.user;
        final isIncoming = item.matchStatus == 'pending' && item.matchDirection == 'incoming';
        final isSent = item.matchStatus == 'pending' && item.matchDirection != 'incoming';
        final isConnected = item.matchStatus == 'accepted';
        final busy = _busyIds.contains(u.id);
        final sub = [
          if (u.exam.isNotEmpty) u.exam,
          if ((u.city ?? '').isNotEmpty) u.city!,
          _cap(u.level),
        ].where((p) => p.isNotEmpty).join(' · ');

        return FadeSlideIn(
          delay: Duration(milliseconds: 25 * (i < 8 ? i : 8)),
          child: TgListRow(
            leading: TgAvatar(name: u.name.isNotEmpty ? u.name : '?', imageUrl: u.avatarUrl),
            title: u.name.isNotEmpty ? u.name : 'Student',
            titleBadge: u.isPro ? const ProBadge(size: 9) : null,
            meta: item.sameField ? 'Same field' : null,
            metaColor: kPrimary,
            subtitle: sub,
            showDivider: i != visible.length - 1,
            onTap: () => _showProfile(item),
            trailingCenter: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.chat_bubble_outline, size: 20, color: kPrimary),
                  tooltip: 'Message',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: () => _openDm(u),
                ),
                if (isConnected)
                  Padding(
                    padding: const EdgeInsets.only(left: 2, right: 4),
                    child: Text('Connected', style: tgStyle(13.5, w: FontWeight.w500, color: kSuccess)),
                  )
                else if (isSent)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, right: 6),
                    child: Text('Sent', style: tgStyle(13.5, color: context.tg.sub)),
                  )
                else
                  SizedBox(
                    height: 32,
                    child: FilledButton(
                      onPressed: busy ? null : () => (isIncoming ? _accept(u) : _connect(u)),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        shape: const StadiumBorder(),
                        textStyle: tgStyle(13.5, w: FontWeight.w500),
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(isIncoming ? 'Accept' : 'Connect'),
                    ),
                  ),
              ],
            ),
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

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: TgGlass(
        radius: 20,
        blur: 10,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        gradientColors: selected
            ? [
                const Color(0xFF5BB6F5).withValues(alpha: c.isDark ? 0.30 : 0.22),
                kPrimary.withValues(alpha: c.isDark ? 0.18 : 0.12),
              ]
            : null,
        borderColor: selected ? kPrimary.withValues(alpha: 0.45) : c.divider,
        child: Text(
          label,
          style: tgStyle(
            13,
            w: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? kPrimary : c.sub,
          ),
        ),
      ),
    );
  }
}
