import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/history_model.dart';
import '../../models/schedule_model.dart' show timeAgo;
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/animations.dart';

/// Saved topic-wise AI chats. Pops with the chosen chat id, or 0 for a new chat.
class ChatHistoryScreen extends StatefulWidget {
  const ChatHistoryScreen({super.key});

  @override
  State<ChatHistoryScreen> createState() => _ChatHistoryScreenState();
}

class _ChatHistoryScreenState extends State<ChatHistoryScreen> {
  List<AiChat> _chats = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<ApiService>().get('/chats/list');
      if (!mounted) return;
      setState(() {
        _chats = (res.data['data'] as List)
            .map((j) => AiChat.fromJson(Map<String, dynamic>.from(j as Map)))
            .toList();
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = apiErrorMessage(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _rename(AiChat c) async {
    final t = await promptTgText(context, title: 'Rename chat', initial: c.topic, hint: 'Topic');
    if (t == null || t.isEmpty || t == c.topic || !mounted) return;
    try {
      await context.read<ApiService>().post('/chats/rename', {'chat_id': c.id, 'topic': t});
      if (mounted) setState(() => _chats = [for (final x in _chats) x.id == c.id ? x.renamed(t) : x]);
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _delete(AiChat c) async {
    final ok = await confirmTg(context,
        title: 'Delete chat', message: 'Delete "${c.topic}" and all its messages?', confirmLabel: 'Delete', danger: true);
    if (!ok || !mounted) return;
    try {
      await context.read<ApiService>().post('/chats/delete', {'chat_id': c.id});
      if (mounted) setState(() => _chats.removeWhere((x) => x.id == c.id));
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  void _actions(AiChat c) {
    showTgActions(context, title: c.topic, actions: [
      TgAction(Icons.chat_outlined, 'Open chat', () => Navigator.pop(context, c.id)),
      TgAction(Icons.edit_outlined, 'Rename', () => _rename(c)),
      TgAction(Icons.delete_outline, 'Delete chat', () => _delete(c), danger: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TgSearchAppBar(
        title: 'AI chats',
        hint: 'Search topics',
        onSearch: (q) => setState(() => _query = q.trim().toLowerCase()),
      ),
      body: _loading
          ? const TgSkeletonList(count: 6)
          : RefreshIndicator(color: kPrimary, onRefresh: _load, child: _buildBody()),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-new-chat',
        tooltip: 'New chat',
        onPressed: () => Navigator.pop(context, 0),
        child: const Icon(Icons.add_comment_outlined),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load chats",
          message: _error,
          actionLabel: 'Try again',
          onAction: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    if (_chats.isEmpty) {
      return TgScrollFill(
        child: TgEmptyState(
          icon: Icons.forum_outlined,
          title: 'No saved chats yet',
          message: 'Every conversation with the AI Tutor is saved here by topic so you can come back to it.',
          actionLabel: 'Start a chat',
          onAction: () => Navigator.pop(context, 0),
        ),
      );
    }
    final items = _query.isEmpty
        ? _chats
        : _chats.where((c) => c.topic.toLowerCase().contains(_query) || c.preview.toLowerCase().contains(_query)).toList();
    if (items.isEmpty) {
      return TgScrollFill(
        child: TgEmptyState(icon: Icons.search_off, title: 'No results', message: 'No chats match "$_query".'),
      );
    }
    return FadeSlideIn(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final c = items[i];
          final preview = normalizeAiText(c.preview).replaceAll('**', '').replaceAll('\n', ' ');
          final ago = timeAgo(c.updatedAt);
          return TgListRow(
            leading: TgAvatar(name: c.topic),
            title: c.topic,
            meta: ago == 'now' ? 'now' : (ago.contains('/') ? ago : formatTime(c.updatedAt)),
            subtitle: preview.isEmpty ? '${c.messageCount} messages' : preview,
            trailing: c.exam.isNotEmpty ? TgBadge(c.exam, color: const Color(0xFFC4C9CC)) : null,
            showDivider: i != items.length - 1,
            onTap: () => Navigator.pop(context, c.id),
            onLongPress: () => _actions(c),
          );
        },
      ),
    );
  }
}
