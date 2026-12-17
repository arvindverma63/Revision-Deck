import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'cached_image.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:provider/provider.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_theme.dart';
import '../models/ai_quota.dart';
import '../models/group_message_model.dart'
    show ChatPresence, GroupMessage, MessageReaction, MessageReply, MessageStatus;
import '../models/social_models.dart' show kUrlRegex;
import '../services/api_service.dart';
import 'pro_widgets.dart';
import 'tg_widgets.dart';
import 'chat_wallpaper.dart';
import 'chat_photo_viewer.dart';

const _kMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String formatTime(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String formatDay(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  final base = '${t.day} ${_kMonths[t.month - 1]}';
  return t.year == now.year ? base : '$base ${t.year}';
}

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

List<String> _tableCells(String line) {
  var s = line.trim();
  if (s.startsWith('|')) s = s.substring(1);
  if (s.endsWith('|')) s = s.substring(0, s.length - 1);
  return s.split('|').map((c) => c.trim()).toList();
}

bool _isTableSeparator(String line) => RegExp(r'^\s*\|?[\s:|-]+\|?\s*$').hasMatch(line) && line.contains('-');

/// Turns markdown tables into "**first cell**" + "Header: value" lines, which read well in a narrow bubble.
String _flattenTables(String text) {
  final lines = text.split('\n');
  final out = <String>[];
  var i = 0;
  while (i < lines.length) {
    final isTable = lines[i].trim().startsWith('|') && i + 1 < lines.length && _isTableSeparator(lines[i + 1]);
    if (!isTable) {
      out.add(lines[i]);
      i++;
      continue;
    }
    final headers = _tableCells(lines[i]);
    i += 2;
    while (i < lines.length && lines[i].trim().startsWith('|')) {
      final cells = _tableCells(lines[i]);
      if (cells.isNotEmpty && cells.first.isNotEmpty) out.add('**${cells.first.replaceAll('**', '')}**');
      for (var c = 1; c < cells.length; c++) {
        if (cells[c].isEmpty) continue;
        final label = c < headers.length ? headers[c].replaceAll('**', '') : '';
        final value = cells[c].replaceAll(RegExp(r'\s*<br\s*/?>\s*', caseSensitive: false), '\n');
        out.add(label.isEmpty ? value : '$label: $value');
      }
      out.add('');
      i++;
    }
  }
  return out.join('\n');
}

const _kLatexSymbols = {
  'cap': '∩',
  'cup': '∪',
  'times': '×',
  'cdot': '·',
  'div': '÷',
  'pm': '±',
  'le': '≤',
  'leq': '≤',
  'ge': '≥',
  'geq': '≥',
  'neq': '≠',
  'ne': '≠',
  'approx': '≈',
  'infty': '∞',
  'sum': 'Σ',
  'prod': 'Π',
  'int': '∫',
  'sqrt': '√',
  'alpha': 'α',
  'beta': 'β',
  'gamma': 'γ',
  'delta': 'δ',
  'Delta': 'Δ',
  'theta': 'θ',
  'lambda': 'λ',
  'mu': 'μ',
  'pi': 'π',
  'sigma': 'σ',
  'Sigma': 'Σ',
  'omega': 'ω',
  'Omega': 'Ω',
  'epsilon': 'ε',
  'phi': 'φ',
  'rho': 'ρ',
  'rightarrow': '→',
  'to': '→',
  'leftarrow': '←',
  'Rightarrow': '⇒',
  'iff': '⇔',
  'in': '∈',
  'notin': '∉',
  'subset': '⊂',
  'forall': '∀',
  'exists': '∃',
  'partial': '∂',
  'nabla': '∇',
  'degree': '°',
  'circ': '°',
};

/// Converts common inline LaTeX into readable Unicode text.
String _cleanLatex(String t) {
  var s = t.replaceAll(RegExp(r'\$\$?'), '');
  for (var i = 0; i < 3; i++) {
    s = s.replaceAllMapped(RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}'), (m) => '(${m[1]})/(${m[2]})');
    s = s.replaceAllMapped(RegExp(r'\\sqrt\{([^{}]*)\}'), (m) => '√(${m[1]})');
  }
  s = s
      .replaceAllMapped(RegExp(r'\^\{([^{}]*)\}'), (m) => '^${m[1]}')
      .replaceAllMapped(RegExp(r'_\{([^{}]*)\}'), (m) => '_${m[1]}')
      .replaceAll(RegExp(r'\\[,;:! ]'), ' ')
      .replaceAll(r'\left', '')
      .replaceAll(r'\right', '')
      .replaceAllMapped(RegExp(r'\\(text|mathrm|mathbf|operatorname)\{([^{}]*)\}'), (m) => m[2]!)
      .replaceAllMapped(RegExp(r'\\([A-Za-z]+)'), (m) => _kLatexSymbols[m[1]] ?? m[1]!);
  return s;
}

/// Normalises AI replies (markdown, HTML breaks, tables, LaTeX) into plain chat text with `**bold**` markers.
String normalizeAiText(String text) {
  var t = _flattenTables(text.replaceAll('\r\n', '\n'));
  t = t.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  t = t.replaceAll(RegExp(r'</?(p|div|ul|ol|li|b|strong|i|em)[^>]*>', caseSensitive: false), '');
  t = t.replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
  t = t
      .replaceAllMapped(RegExp(r'^#{1,6}\s*(.+)$', multiLine: true), (m) => '**${m[1]!.replaceAll('**', '').trim()}**')
      .replaceAll(r'\(', '')
      .replaceAll(r'\)', '')
      .replaceAll(r'\[', '')
      .replaceAll(r'\]', '')
      .replaceAll('`', '');
  t = _cleanLatex(t)
      .replaceAll(RegExp(r'^\s*-{3,}\s*$', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*[-*•]\s+', multiLine: true), '• ')
      .replaceAll(RegExp(r'\*{4,}'), '')
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

/// Renders `**bold**` spans from an AI reply after normalising it.
TextSpan richMessage(String text, TextStyle style) {
  final cleaned = normalizeAiText(text);
  final spans = <TextSpan>[];
  final parts = cleaned.split('**');
  for (var i = 0; i < parts.length; i++) {
    if (parts[i].isEmpty) continue;
    spans.add(TextSpan(
      text: parts[i].replaceAll('*', ''),
      style: i.isOdd ? style.copyWith(fontWeight: FontWeight.w600) : null,
    ));
  }
  return TextSpan(style: style, children: spans);
}

class TgChatBackground extends StatelessWidget {
  final Widget child;
  const TgChatBackground({super.key, required this.child});

  /// The chat wallpaper chosen in Settings → Chat wallpaper.
  @override
  Widget build(BuildContext context) => ChatWallpaperView(child: child);
}

class TgDatePill extends StatelessWidget {
  final String label;
  const TgDatePill(this.label, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: TgGlass(
          radius: 14,
          blur: 10,
          darkOverlay: true,
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          child: Text(label, style: tgStyle(12.5, w: FontWeight.w500, color: Colors.white)),
        ),
      );
}

class TgServicePill extends StatelessWidget {
  final String title;
  final String? message;
  const TgServicePill({super.key, required this.title, this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: TgGlass(
          radius: 18,
          blur: 14,
          darkOverlay: true,
          margin: const EdgeInsets.all(32),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, textAlign: TextAlign.center, style: tgStyle(15, w: FontWeight.w500, color: Colors.white)),
              if (message != null) ...[
                const SizedBox(height: 4),
                Text(message!,
                    textAlign: TextAlign.center, style: tgStyle(13.5, color: Colors.white.withValues(alpha: 0.92))),
              ],
            ],
          ),
        ),
      );
}

class TgBubble extends StatelessWidget {
  final String text;
  final bool isMe;
  final String? senderName;

  /// Original author when forwarded: shows "Forwarded from …" at the top of the bubble.
  final String? forwardedFrom;
  final DateTime? time;
  final bool pending;
  final bool tail;
  final bool edited;
  final Widget? avatar;
  final bool showAvatarSpace;
  final bool rich;
  final Color? textColor;
  final Widget? media;
  final ValueChanged<String>? onLinkTap;
  final MessageReply? replyTo;
  final VoidCallback? onReplyTap;
  final String? myUid;
  final bool highlighted;

  /// Ticks for my messages. null = one tick (or a clock while [pending]).
  final MessageStatus? status;

  const TgBubble({
    super.key,
    required this.text,
    required this.isMe,
    this.senderName,
    this.forwardedFrom,
    this.time,
    this.pending = false,
    this.tail = true,
    this.edited = false,
    this.avatar,
    this.showAvatarSpace = false,
    this.rich = false,
    this.textColor,
    this.media,
    this.onLinkTap,
    this.replyTo,
    this.onReplyTap,
    this.myUid,
    this.highlighted = false,
    this.status,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final maxWidth = MediaQuery.of(context).size.width * 0.78;
    final metaColor = isMe ? c.bubbleOutMeta : c.hint;
    final tick = pending ? MessageStatus.pending : (status ?? MessageStatus.sent);
    final baseStyle = tgStyle(15.5, color: textColor ?? c.text, height: 1.3);
    final timeLabel = time != null ? formatTime(time!) : '';
    final metaWidth = (timeLabel.length * 6.6) + (isMe ? 22 : 6) + (edited ? 36 : 0);
    final metaRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (edited) ...[
          Text('edited', style: tgStyle(11, color: metaColor).copyWith(fontStyle: FontStyle.italic)),
          const SizedBox(width: 4),
        ],
        Text(timeLabel, style: tgStyle(12, color: metaColor)),
        if (isMe) ...[
          const SizedBox(width: 3),
          TgTicks(status: tick, size: 15),
        ],
      ],
    );

    final bubble = AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
      decoration: BoxDecoration(
        color: highlighted
            ? Color.alphaBlend(kPrimary.withValues(alpha: 0.22), isMe ? c.bubbleOut : c.surface)
            : (isMe ? c.bubbleOut : c.surface),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(!isMe && tail ? 5 : 16),
          bottomRight: Radius.circular(isMe && tail ? 5 : 16),
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 1, offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (senderName != null && !isMe)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(senderName!, style: tgStyle(14, w: FontWeight.w500, color: avatarColors(senderName!).last)),
            ),
          if (forwardedFrom != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.flip(
                    flipX: true,
                    child: Icon(Icons.reply_rounded, size: 15, color: isMe ? c.bubbleOutMeta : kPrimary),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'Forwarded from '),
                        TextSpan(text: forwardedFrom, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tgStyle(13, color: isMe ? c.bubbleOutMeta : kPrimary),
                    ),
                  ),
                ],
              ),
            ),
          if (replyTo != null)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              child: TgReplyQuote(reply: replyTo!, isMe: isMe, myUid: myUid, onTap: onReplyTap),
            ),
          if (media != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 2),
              child: media!,
            ),
            if (text.isNotEmpty) const SizedBox(height: 6),
          ],
          if (text.isNotEmpty)
            Stack(
              children: [
                Text.rich(TextSpan(
                  children: [
                    rich ? richMessage(text, baseStyle) : _linkifiedSpan(text, baseStyle, onLinkTap),
                    WidgetSpan(child: SizedBox(width: metaWidth, height: 14)),
                  ],
                )),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: metaRow,
                ),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Align(alignment: Alignment.centerRight, widthFactor: 1, child: metaRow),
            ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(top: 2, bottom: tail ? 6 : 1),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe && showAvatarSpace) ...[
            SizedBox(width: 34, child: tail ? avatar : null),
            const SizedBox(width: 6),
          ],
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

// ─── Ticks, reactions, last seen (WhatsApp-style) ────────────────────────────

/// Clock while sending, one grey tick sent, two grey ticks delivered, two blue ticks read.
class TgTicks extends StatelessWidget {
  final MessageStatus status;
  final double size;
  const TgTicks({super.key, required this.status, this.size = 15});

  static Color readColor(BuildContext context) => context.tg.isDark ? const Color(0xFF4FC3F7) : const Color(0xFF0EA5E9);

  @override
  Widget build(BuildContext context) {
    final grey = context.tg.isDark ? const Color(0xFF9FB3C8) : const Color(0xFF7C8BA1);
    final (icon, color, label) = switch (status) {
      MessageStatus.pending => (Icons.schedule, grey, 'Sending'),
      MessageStatus.sent => (Icons.done, grey, 'Sent'),
      MessageStatus.delivered => (Icons.done_all, grey, 'Delivered'),
      MessageStatus.read => (Icons.done_all, readColor(context), 'Read'),
    };
    return Semantics(label: label, child: Icon(icon, size: size, color: color));
  }
}

/// Quick reactions offered on long-press, like WhatsApp.
const kQuickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// More emoji behind the "+" button.
const kMoreReactions = [
  '👍',
  '❤️',
  '😂',
  '😮',
  '😢',
  '🙏',
  '🔥',
  '👏',
  '🎉',
  '💯',
  '✅',
  '❌',
  '😍',
  '🤩',
  '😎',
  '🤔',
  '😅',
  '🙌',
  '💪',
  '🤝',
  '👌',
  '✌️',
  '🙂',
  '😊',
  '😁',
  '🥳',
  '😴',
  '😤',
  '😡',
  '🤯',
  '😱',
  '🥺',
  '😇',
  '🤗',
  '🫡',
  '👀',
  '📚',
  '📝',
  '🧠',
  '⭐',
  '🏆',
  '🎯',
  '💡',
  '⏰',
  '☕',
  '🚀',
  '💙',
  '💔',
];

/// The emoji row at the top of the message menu. [selected] is my current reaction.
class TgReactionBar extends StatelessWidget {
  final String? selected;
  final ValueChanged<String> onPick;
  const TgReactionBar({super.key, this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    Widget emojiButton(String e) {
      final sel = e == selected;
      return InkResponse(
        onTap: () {
          HapticFeedback.selectionClick();
          onPick(e);
        },
        radius: 24,
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: sel ? kPrimary.withValues(alpha: c.isDark ? 0.3 : 0.14) : Colors.transparent,
          ),
          child: Text(e, style: const TextStyle(fontSize: 26)),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: c.divider),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final e in kQuickReactions) emojiButton(e),
          InkResponse(
            radius: 24,
            onTap: () async {
              final picked = await _pickMoreEmoji(context, selected);
              if (picked != null) onPick(picked);
            },
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.surface, border: Border.all(color: c.divider)),
              child: Icon(Icons.add, size: 22, color: c.sub),
            ),
          ),
        ],
      ),
    );
  }

  static Future<String?> _pickMoreEmoji(BuildContext context, String? selected) {
    return showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TgSheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
              child: Text('React with', style: tgStyle(16, w: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final e in kMoreReactions)
                    InkResponse(
                      radius: 26,
                      onTap: () => Navigator.pop(ctx, e),
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: e == selected ? kPrimary.withValues(alpha: 0.14) : Colors.transparent,
                        ),
                        child: Text(e, style: const TextStyle(fontSize: 28)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The small reactions pill under a message ("👍❤️ 3"). Tap to see who reacted.
class TgReactionsPill extends StatelessWidget {
  final List<MessageReaction> reactions;
  final VoidCallback? onTap;
  const TgReactionsPill({super.key, required this.reactions, this.onTap});

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();
    final c = context.tg;
    final total = reactions.fold<int>(0, (s, r) => s + r.count);
    final mine = reactions.any((r) => r.mine);
    return Material(
      color: c.surface,
      shape: StadiumBorder(
        side: BorderSide(color: mine ? kPrimary.withValues(alpha: 0.5) : c.divider),
      ),
      elevation: 1,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final r in reactions.take(3)) Text(r.emoji, style: const TextStyle(fontSize: 14.5)),
              if (total > 1) ...[
                const SizedBox(width: 3),
                Text('$total', style: tgStyle(12.5, w: FontWeight.w600, color: c.sub)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lists who reacted with what. Tapping my own row removes my reaction.
Future<void> showReactionsSheet(
  BuildContext context, {
  required List<MessageReaction> reactions,
  required String myUid,
  required VoidCallback onRemoveMine,
}) {
  final rows = [
    for (final r in reactions)
      for (final u in r.users) (emoji: r.emoji, id: u.id, name: u.name),
  ]..sort((a, b) => (a.id == myUid ? 0 : 1).compareTo(b.id == myUid ? 0 : 1));
  final total = reactions.fold<int>(0, (s, r) => s + r.count);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.6),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TgSheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
              child: Text('$total ${total == 1 ? 'reaction' : 'reactions'}', style: tgStyle(16, w: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final r in reactions)
                    Chip(
                      label: Text('${r.emoji} ${r.count}'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final row in rows)
                    ListTile(
                      leading: TgAvatar(name: row.name, size: 38),
                      title: Text(row.id == myUid ? 'You' : row.name, style: tgStyle(15.5, w: FontWeight.w500)),
                      subtitle: row.id == myUid ? Text('Tap to remove', style: tgStyle(13, color: ctx.tg.sub)) : null,
                      trailing: Text(row.emoji, style: const TextStyle(fontSize: 24)),
                      onTap: row.id == myUid
                          ? () {
                              Navigator.pop(ctx);
                              onRemoveMine();
                            }
                          : null,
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

/// "online", "last seen today at 10:42", "last seen yesterday at 21:05", "last seen 12 Dec at 09:15".
String formatLastSeen(ChatPresence p, {DateTime? now}) {
  if (p.online) return 'online';
  final seen = p.lastSeen;
  if (seen == null) return '';
  final n = now ?? DateTime.now();
  final time = formatTime(seen);
  if (isSameDay(seen, n)) return 'last seen today at $time';
  if (isSameDay(seen, n.subtract(const Duration(days: 1)))) return 'last seen yesterday at $time';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final day = '${seen.day} ${months[seen.month - 1]}${seen.year != n.year ? ' ${seen.year}' : ''}';
  return 'last seen $day at $time';
}

// ─── Replies (WhatsApp-style) ────────────────────────────────────────────────

/// The quoted message inside a reply bubble. Tap jumps to the original.
class TgReplyQuote extends StatelessWidget {
  final MessageReply reply;
  final bool isMe;
  final String? myUid;
  final VoidCallback? onTap;

  const TgReplyQuote({super.key, required this.reply, required this.isMe, this.myUid, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final mine = myUid != null && reply.userId == myUid;
    final accent = mine ? kPrimary : avatarColors(reply.userName).last;
    final bg = isMe
        ? Colors.black.withValues(alpha: c.isDark ? 0.18 : 0.05)
        : accent.withValues(alpha: c.isDark ? 0.16 : 0.08);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3.5, color: accent),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 5, 10, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(mine ? 'You' : reply.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tgStyle(13.5, w: FontWeight.w600, color: accent)),
                      const SizedBox(height: 1),
                      Text(reply.snippet.isEmpty ? 'Message' : reply.snippet,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tgStyle(13.5, color: c.sub, height: 1.25)),
                    ],
                  ),
                ),
              ),
              if (reply.imageUrl != null && !reply.isPoll)
                cachedImage(reply.imageUrl!,
                    width: 44, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 0)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Swipe a message to the right to reply, like WhatsApp. A reply icon follows the finger
/// and the action fires (with a haptic tick) once it passes the threshold.
class TgSwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback? onReply;
  const TgSwipeToReply({super.key, required this.child, this.onReply});

  @override
  State<TgSwipeToReply> createState() => _TgSwipeToReplyState();
}

class _TgSwipeToReplyState extends State<TgSwipeToReply> with SingleTickerProviderStateMixin {
  static const _threshold = 64.0;
  static const _max = 90.0;
  // Created on first swipe only: most rows are never swiped, and creating it lazily inside
  // dispose() (as scrolling removes rows) threw "deactivated widget's ancestor" errors.
  AnimationController? _backCtl;
  AnimationController get _back =>
      _backCtl ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
        ..addListener(() {
          if (mounted) setState(() => _dx = _from * (1 - Curves.easeOut.transform(_backCtl!.value)));
        });
  double _dx = 0;
  double _from = 0;
  bool _armed = false;

  void _update(DragUpdateDetails d) {
    if (_backCtl?.isAnimating ?? false) _backCtl!.stop();
    setState(() {
      _dx = (_dx + d.delta.dx).clamp(0.0, _max);
      // Resistance past the threshold.
      if (_dx > _threshold) _dx = _threshold + (_dx - _threshold) * 0.5;
    });
    final armedNow = _dx >= _threshold;
    if (armedNow && !_armed) HapticFeedback.lightImpact();
    _armed = armedNow;
  }

  void _end([DragEndDetails? _]) {
    if (_armed) widget.onReply?.call();
    _armed = false;
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onReply == null) return widget.child;
    final progress = (_dx / _threshold).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _end,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dx > 4)
            Positioned(
              left: 6,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.6 + 0.4 * progress,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.22), shape: BoxShape.circle),
                    child: const Icon(Icons.reply_rounded, size: 19, color: Colors.white),
                  ),
                ),
              ),
            ),
          Transform.translate(offset: Offset(_dx, 0), child: widget.child),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _backCtl?.dispose();
    super.dispose();
  }
}

/// "Replying to …" bar shown above the chat input.
class TgReplyBar extends StatelessWidget {
  final MessageReply reply;
  final String? myUid;
  final VoidCallback onClose;
  const TgReplyBar({super.key, required this.reply, required this.onClose, this.myUid});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final mine = myUid != null && reply.userId == myUid;
    final accent = mine ? kPrimary : avatarColors(reply.userName).last;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.divider),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        children: [
          const Icon(Icons.reply_rounded, color: kPrimary, size: 22),
          const SizedBox(width: 8),
          Container(
              width: 3, height: 34, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(mine ? 'Replying to yourself' : 'Replying to ${reply.userName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tgStyle(13, w: FontWeight.w600, color: accent)),
                Text(reply.snippet.isEmpty ? 'Message' : reply.snippet,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: tgStyle(13.5, color: c.sub)),
              ],
            ),
          ),
          if (reply.imageUrl != null && !reply.isPoll)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: cachedImage(reply.imageUrl!,
                    width: 36, height: 36, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              ),
            ),
          IconButton(
            icon: Icon(Icons.close, size: 19, color: c.hint),
            tooltip: 'Cancel reply',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// Scrolls a reversed chat list until the message with [key] is built, then centres it.
/// Older messages sit at larger offsets in a reversed list, so it pages upward.
/// Remembers where each message row is on screen, for jump-to-reply.
///
/// Chat rows used to carry a GlobalKey each; in a lazily built list whose rows shift every time a
/// message, reaction or receipt arrives, that caused "Duplicate GlobalKey" crashes while scrolling.
/// Rows now use plain ValueKeys and register their context here instead.
class ChatAnchors {
  final Map<int, BuildContext> _contexts = {};

  BuildContext? contextOf(int id) {
    final c = _contexts[id];
    return (c != null && c.mounted) ? c : null;
  }
}

/// Registers [child]'s context under message [id] while it is on screen.
class ChatAnchor extends StatefulWidget {
  final ChatAnchors anchors;
  final int id;
  final Widget child;
  const ChatAnchor({super.key, required this.anchors, required this.id, required this.child});

  @override
  State<ChatAnchor> createState() => _ChatAnchorState();
}

class _ChatAnchorState extends State<ChatAnchor> {
  @override
  void initState() {
    super.initState();
    widget.anchors._contexts[widget.id] = context;
  }

  @override
  void didUpdateWidget(covariant ChatAnchor old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.anchors != widget.anchors) {
      if (identical(old.anchors._contexts[old.id], context)) old.anchors._contexts.remove(old.id);
      widget.anchors._contexts[widget.id] = context;
    }
  }

  @override
  void dispose() {
    if (identical(widget.anchors._contexts[widget.id], context)) widget.anchors._contexts.remove(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Finds a list row's index from its ValueKey(message id), so rows keep their state when messages
/// are inserted above them instead of being rebuilt at the wrong position.
int? Function(Key) chatRowIndexFinder(List<GroupMessage> rows) {
  final byId = {for (var i = 0; i < rows.length; i++) rows[i].id: i};
  return (key) => key is ValueKey<int> ? byId[key.value] : null;
}

Future<bool> scrollToChatMessage(ScrollController controller, BuildContext? Function() find) async {
  for (var i = 0; i < 40; i++) {
    final ctx = find();
    if (ctx != null && ctx.mounted) {
      await Scrollable.ensureVisible(ctx,
          alignment: 0.5, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      return true;
    }
    if (!controller.hasClients) return false;
    final pos = controller.position;
    if (pos.pixels >= pos.maxScrollExtent) return false;
    await controller.animateTo(
      (pos.pixels + pos.viewportDimension * 0.8).clamp(0.0, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 90),
      curve: Curves.linear,
    );
  }
  return false;
}

TextSpan _linkifiedSpan(String text, TextStyle style, ValueChanged<String>? onLinkTap) {
  if (onLinkTap == null) return TextSpan(text: text, style: style);
  final matches = kUrlRegex.allMatches(text).toList();
  if (matches.isEmpty) return TextSpan(text: text, style: style);

  final children = <InlineSpan>[];
  var cursor = 0;
  for (final m in matches) {
    if (m.start > cursor) {
      children.add(TextSpan(text: text.substring(cursor, m.start)));
    }
    final urlText = m.group(0)!;
    children.add(TextSpan(
      text: urlText,
      style: style.copyWith(color: kPrimary, decoration: TextDecoration.underline),
      recognizer: TapGestureRecognizer()..onTap = () => onLinkTap(urlText),
    ));
    cursor = m.end;
  }
  if (cursor < text.length) {
    children.add(TextSpan(text: text.substring(cursor)));
  }
  return TextSpan(style: style, children: children);
}

class TgTypingBubble extends StatefulWidget {
  final String label;
  const TgTypingBubble({super.key, this.label = 'typing'});

  @override
  State<TgTypingBubble> createState() => _TgTypingBubbleState();
}

class _TgTypingBubbleState extends State<TgTypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 2, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: context.tg.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
            bottomLeft: Radius.circular(5),
          ),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 1, offset: const Offset(0, 1)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.label, style: tgStyle(14, color: kPrimary)),
            const SizedBox(width: 6),
            AnimatedBuilder(
              animation: _c,
              builder: (_, __) => Row(
                children: List.generate(3, (i) {
                  final phase = ((_c.value * 3) - i).clamp(0.0, 1.0);
                  final opacity = 0.3 + 0.7 * (1 - (phase - 0.5).abs() * 2).clamp(0.0, 1.0);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Opacity(
                      opacity: opacity,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(color: kPrimary, shape: BoxShape.circle),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
}

class TgChatInput extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final bool enabled;
  final bool canSendEmpty;
  final String hint;
  final Widget? leading;
  final FocusNode? focusNode;

  const TgChatInput({
    super.key,
    required this.controller,
    required this.onSend,
    this.enabled = true,
    this.canSendEmpty = false,
    this.hint = 'Message',
    this.leading,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return SafeArea(
      top: false,
      child: TgGlass(
        radius: 25,
        blur: 16,
        margin: const EdgeInsets.fromLTRB(10, 4, 10, 8),
        padding: const EdgeInsets.fromLTRB(4, 2, 5, 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (leading != null) leading! else const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                style: tgStyle(15.5, color: c.text),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: tgStyle(15.5, color: c.hint),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, v, __) {
                final canSend = enabled && (canSendEmpty || v.text.trim().isNotEmpty);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: canSend
                          ? const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF5BB6F5), kPrimary],
                            )
                          : null,
                      color: canSend ? null : Colors.transparent,
                    ),
                    child: IconButton(
                      tooltip: 'Send',
                      padding: EdgeInsets.zero,
                      onPressed: canSend ? onSend : null,
                      icon: Icon(
                        Icons.send_rounded,
                        size: 19,
                        color: canSend ? Colors.white : c.hint,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Small helper so chat screens can show a picker-style chip in the app bar.
class TgAppBarChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const TgAppBarChip({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
            decoration: BoxDecoration(
              color: kPrimary.withValues(alpha: context.tg.isDark ? 0.2 : 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 104),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tgStyle(14, w: FontWeight.w600, color: kPrimary),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, color: kPrimary, size: 20),
              ],
            ),
          ),
        ),
      );
}

const _kDefaultOtherFields = ['CAT', 'CLAT', 'CUET', 'UGC NET', 'Bank PO', 'IELTS'];

Future<String?> pickExam(BuildContext context, String current) async {
  final trimmed = current.trim();
  final options = <String>[
    if (trimmed.isNotEmpty && !kExams.contains(trimmed)) trimmed,
    ...kExams,
  ];
  final picked = await showTgPicker<String>(
    context,
    title: 'Target exam / field',
    options: options,
    selected: trimmed,
    labelOf: (v) => v == 'Other' ? 'Other (type own or AI suggest)' : v,
  );
  if (picked == null || !context.mounted) return null;
  if (picked != 'Other') return picked;

  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CustomFieldSheet(
      initial: (trimmed.isNotEmpty && !kExams.contains(trimmed)) ? trimmed : '',
    ),
  );
}

class _CustomFieldSheet extends StatefulWidget {
  final String initial;
  const _CustomFieldSheet({required this.initial});

  @override
  State<_CustomFieldSheet> createState() => _CustomFieldSheetState();
}

class _CustomFieldSheetState extends State<_CustomFieldSheet> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.initial);
  List<String> _suggestions = List<String>.from(_kDefaultOtherFields);
  bool _loadingAi = false;
  bool _fromAi = false;
  String? _error;

  Future<void> _suggestWithAi() async {
    setState(() {
      _loadingAi = true;
      _error = null;
    });
    try {
      final api = Provider.of<ApiService>(context, listen: false);
      final res = await api.post('/ai/suggest-fields', {'query': _ctrl.text.trim()});
      final data = res.data['data'];
      final raw = data is Map ? (data['fields'] as List?) : null;
      final fields = (raw ?? const []).map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      if (!mounted) return;
      setState(() {
        if (fields.isNotEmpty) _suggestions = fields;
        _fromAi = true;
        _loadingAi = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingAi = false;
        _error = 'Could not reach AI right now — pick a chip or type your own.';
      });
    }
  }

  void _submit([String? value]) {
    final text = (value ?? _ctrl.text).trim();
    if (text.isEmpty) {
      setState(() => _error = 'Enter your field name or tap a suggestion below.');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: TgSheetHandle()),
                const SizedBox(height: 4),
                Text('Custom exam or field', style: tgStyle(18, w: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  'Enter your own exam/course, or type a hint and ask AI to suggest.',
                  style: tgStyle(13.5, color: c.sub),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _ctrl,
                  autofocus: true,
                  maxLength: 45,
                  textCapitalization: TextCapitalization.words,
                  style: tgStyle(15.5, color: c.text),
                  decoration: InputDecoration(
                    hintText: 'e.g. CAT, CLAT, B.Tech CSE, Coding...',
                    counterText: '',
                    errorText: _error,
                    filled: true,
                    fillColor: c.bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    suffixIcon: _loadingAi
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : IconButton(
                            icon: const Icon(Icons.auto_awesome, color: kPrimary),
                            tooltip: 'Suggest with AI',
                            onPressed: _suggestWithAi,
                          ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      _fromAi ? 'AI suggestions' : 'Popular fields',
                      style: tgStyle(13, w: FontWeight.w500, color: c.sub),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _loadingAi ? null : _suggestWithAi,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.auto_awesome, size: 15, color: kPrimary),
                      label: Text(_fromAi ? 'Refresh AI' : 'Suggest with AI',
                          style: tgStyle(13, w: FontWeight.w500, color: kPrimary)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _suggestions
                      .map((s) => InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _submit(s),
                            child: TgGlass(
                              radius: 18,
                              blur: 8,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              child: Text(s, style: tgStyle(13.5, w: FontWeight.w500, color: kPrimary)),
                            ),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _submit(),
                        child: const Text('Use field'),
                      ),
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

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }
}

/// Compact tappable pill showing daily AI allowance (overall or per-feature kind).
class AiQuotaPill extends StatelessWidget {
  final String? kind; // 'chat' | 'deck' | 'quiz' | null
  final VoidCallback? onTap;
  const AiQuotaPill({super.key, this.kind, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AiQuota?>(
      valueListenable: ApiService.aiQuota,
      builder: (context, q, _) {
        if (q == null) return const SizedBox.shrink();
        final exhausted = q.isExhaustedFor(kind);
        final low = q.isLowFor(kind);
        final color = exhausted ? kDanger : (low ? kWarning : kPrimary);
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap ?? () => showAiQuotaSheet(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withValues(alpha: 0.28), width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome, size: 13.5, color: color),
                const SizedBox(width: 5),
                Text(
                  q.labelFor(kind),
                  style: tgStyle(12.5, w: FontWeight.w600, color: color),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> showAiQuotaSheet(BuildContext context) async {
  try {
    Provider.of<ApiService>(context, listen: false).refreshAiQuota();
  } catch (_) {}
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => ValueListenableBuilder<AiQuota?>(
      valueListenable: ApiService.aiQuota,
      builder: (_, q, __) {
        final c = ctx.tg;
        final isPro = q?.isPro ?? false;
        final exp = q?.proExpiresAt;
        final expText = exp != null ? 'Active until ${formatDay(exp)}' : '30-day active plan';

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
          child: Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: TgSheetHandle()),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        TgAvatar(
                          name: 'ai',
                          size: 44,
                          icon: isPro ? Icons.workspace_premium_outlined : Icons.auto_awesome,
                          colors: isPro
                              ? const [Color(0xFF4FAE4E), Color(0xFF28894A)]
                              : const [Color(0xFF6BB8FF), Color(0xFF5568FE)],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isPro ? '${q?.planName ?? 'Pro'} plan' : 'Free Tier · Daily AI Limits',
                                style: tgStyle(17, w: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isPro ? expText : 'Basics stay free. Pro unlocks bigger limits.',
                                style: tgStyle(13.5, color: c.sub),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _QuotaBarRow(
                      icon: Icons.quiz_outlined,
                      label: 'Group AI Quizzes',
                      used: q?.quizUsed ?? 0,
                      limit: q?.quizLimit ?? (isPro ? 30 : 5),
                    ),
                    const SizedBox(height: 12),
                    _QuotaBarRow(
                      icon: Icons.style_outlined,
                      label: 'Flashcard & Deck Builder',
                      used: q?.deckUsed ?? 0,
                      limit: q?.deckLimit ?? (isPro ? 30 : 5),
                    ),
                    const SizedBox(height: 12),
                    _QuotaBarRow(
                      icon: Icons.forum_outlined,
                      label: 'AI Tutor Chats',
                      used: q?.chatUsed ?? 0,
                      limit: q?.chatLimit ?? (isPro ? 50 : 10),
                    ),
                    const SizedBox(height: 12),
                    _QuotaBarRow(
                      icon: Icons.photo_camera_outlined,
                      label: 'Photo Doubts',
                      used: q?.photoUsed ?? 0,
                      limit: q?.photoLimit ?? (isPro ? 15 : 2),
                    ),
                    const SizedBox(height: 12),
                    _QuotaBarRow(
                      icon: Icons.document_scanner_outlined,
                      label: 'Notes/PDF → Flashcards',
                      used: q?.notesUsed ?? 0,
                      limit: q?.notesLimit ?? (isPro ? 10 : 1),
                    ),
                    const SizedBox(height: 12),
                    _QuotaBarRow(
                      icon: Icons.timer_outlined,
                      label: isPro ? 'Mock Tests (per day)' : 'Mock Tests (per week)',
                      used: q?.mockUsed ?? 0,
                      limit: q?.mockLimit ?? (isPro ? 5 : 1),
                    ),
                    const SizedBox(height: 14),
                    ProPerksCard(isPro: isPro),
                    const SizedBox(height: 8),
                    Text(
                      'Daily usage resets every day at 00:00 UTC.',
                      style: tgStyle(12, color: c.hint),
                    ),
                    if (!isPro) ...[
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          showProSheet(context);
                        },
                        icon: const Icon(Icons.workspace_premium_outlined, size: 19),
                        label: const Text('See Pro plans · from ₹33/month'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _QuotaBarRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int used;
  final int limit;
  const _QuotaBarRow({
    required this.icon,
    required this.label,
    required this.used,
    required this.limit,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final remaining = (limit - used).clamp(0, limit);
    final fraction = limit > 0 ? (used / limit).clamp(0.0, 1.0) : 0.0;
    final color = remaining <= 0 ? kDanger : (remaining <= (limit >= 30 ? 5 : 2) ? kWarning : kPrimary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: c.sub),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: tgStyle(14, w: FontWeight.w500, color: c.text))),
            Text(
              '$used / $limit used',
              style: tgStyle(13, w: FontWeight.w600, color: color),
            ),
            Text(' · $remaining left', style: tgStyle(12.5, color: c.sub)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 6,
            backgroundColor: c.bg,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class UpgradeProButton extends StatefulWidget {
  final VoidCallback onUpgraded;
  final String plan; // monthly | yearly
  final String? label;
  const UpgradeProButton({super.key, required this.onUpgraded, this.plan = 'monthly', this.label});

  @override
  State<UpgradeProButton> createState() => _UpgradeProButtonState();
}

class _UpgradeProButtonState extends State<UpgradeProButton> {
  bool _busy = false;
  Razorpay? _razorpay;
  String _pendingOrderId = '';

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _razorpay = Razorpay();
      _razorpay!.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess);
      _razorpay!.on(Razorpay.EVENT_PAYMENT_ERROR, _onPaymentError);
      _razorpay!.on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
    }
  }

  Future<void> _onPaymentSuccess(PaymentSuccessResponse response) async {
    if (!mounted) return;
    final api = Provider.of<ApiService>(context, listen: false);
    try {
      final res = await api.post('/payments/verify', {
        'order_id': response.orderId ?? _pendingOrderId,
        'payment_id': response.paymentId ?? '',
        'signature': response.signature ?? '',
      });
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      if (data['is_pro'] == true) {
        await api.me(refresh: true);
        if (mounted) widget.onUpgraded();
        return;
      }
      if (mounted) showTgSnack(context, 'Payment verification pending. Please try Verify again.');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onPaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    setState(() => _busy = false);
    final msg = (response.message ?? '').trim();
    showTgSnack(context, msg.isNotEmpty ? msg : 'Payment was cancelled.');
  }

  void _onExternalWallet(ExternalWalletResponse response) {
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _startCheckout() async {
    if (_busy) return;
    setState(() => _busy = true);
    final api = Provider.of<ApiService>(context, listen: false);
    try {
      final res = await api.post('/payments/create-order', {'plan': widget.plan});
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      if (data['already_pro'] == true) {
        await api.me(refresh: true);
        if (mounted) widget.onUpgraded();
        return;
      }

      final keyId = (data['key_id'] ?? '').toString();
      final orderId = (data['order_id'] ?? '').toString();
      final amount = (data['amount'] as num?)?.toInt() ?? 5000;
      final currency = (data['currency'] ?? 'INR').toString();
      _pendingOrderId = orderId;

      if (_razorpay != null && keyId.isNotEmpty && orderId.isNotEmpty) {
        Map<String, dynamic>? me;
        try {
          me = await api.me();
        } catch (_) {}
        final prefill = <String, String>{};
        final email = (me?['email'] ?? '').toString().trim();
        final phone = (me?['phone'] ?? '').toString().trim();
        if (email.isNotEmpty) prefill['email'] = email;
        if (phone.isNotEmpty) prefill['contact'] = phone;

        _razorpay!.open({
          'key': keyId,
          'amount': amount,
          'currency': currency,
          'order_id': orderId,
          'name': 'RevisionDeck Pro',
          'description': widget.plan == 'yearly' ? 'Yearly Pro · 365 days' : 'Monthly Standard · 30 days',
          if (prefill.isNotEmpty) 'prefill': prefill,
          'theme': {'color': '#2563EB'},
        });
        return;
      }

      // Fallback on platforms without native Razorpay SDK (e.g. web).
      final url = (data['checkout_url'] ?? '').toString();
      final uri = Uri.tryParse(url);
      if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (mounted) showTgSnack(context, 'Could not open payment page.');
        return;
      }
      if (!mounted) return;
      final upgraded = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PaymentVerifyDialog(orderId: orderId),
      );
      if (upgraded == true && mounted) {
        widget.onUpgraded();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showTgSnack(context, apiErrorMessage(e));
      }
    } finally {
      if (mounted && _razorpay == null) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _razorpay?.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF56AEFF), kPrimary],
          ),
        ),
        child: ElevatedButton.icon(
          onPressed: _busy ? null : _startCheckout,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: tgStyle(15, w: FontWeight.w600),
          ),
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.workspace_premium_outlined, size: 19),
          label: Text(widget.label ?? (widget.plan == 'yearly' ? 'Get Yearly Pro · ₹399' : 'Get Monthly Pro · ₹50')),
        ),
      ),
    );
  }
}

class _PaymentVerifyDialog extends StatefulWidget {
  final String orderId;
  const _PaymentVerifyDialog({required this.orderId});

  @override
  State<_PaymentVerifyDialog> createState() => _PaymentVerifyDialogState();
}

class _PaymentVerifyDialogState extends State<_PaymentVerifyDialog> {
  late final AppLifecycleListener _lifecycle;
  bool _checking = false;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _checkStatus);
  }

  Future<void> _checkStatus() async {
    if (_checking || !mounted) return;
    setState(() {
      _checking = true;
      _statusMsg = null;
    });
    final api = Provider.of<ApiService>(context, listen: false);
    try {
      final res = await api.post('/payments/verify', {'order_id': widget.orderId});
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      final isPro = data['is_pro'] == true;
      if (isPro) {
        await api.me(refresh: true);
        if (mounted) Navigator.pop(context, true);
        return;
      }
      if (mounted) {
        setState(() {
          _checking = false;
          _statusMsg = 'Payment not completed yet. Finish checkout in browser and tap Check again.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _checking = false;
          _statusMsg = apiErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Completing Razorpay checkout'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_checking)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: CircularProgressIndicator(),
            ),
          Text(
            _statusMsg ?? 'Finish the payment in Razorpay, then return here. Pro status updates automatically.',
            style: tgStyle(14, color: context.tg.sub, height: 1.4),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _checking ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _checking ? null : _checkStatus,
          child: const Text('Verify payment'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }
}

/// Compact floating glassy pending-image preview bar shown above the compose pill.
class AttachmentPreviewBar extends StatelessWidget {
  final String path;
  final VoidCallback onClear;
  const AttachmentPreviewBar({super.key, required this.path, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return TgGlass(
      radius: 18,
      blur: 14,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 2),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: kIsWeb
                ? const SizedBox(width: 44, height: 44, child: Icon(Icons.image, color: kPrimary))
                : Image.file(File(path), width: 44, height: 44, fit: BoxFit.cover),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Image ready to send', style: tgStyle(13.5, w: FontWeight.w500, color: kPrimary)),
          ),
          IconButton(
            icon: Icon(Icons.close, color: c.sub, size: 19),
            tooltip: 'Remove image',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}

/// Shared chat bubble photo with memory-bounded decode and full-screen zoom.
class ChatBubbleImage extends StatelessWidget {
  final String? imageUrl;
  final String? localPath;
  final GroupMessage? message;
  const ChatBubbleImage({super.key, this.imageUrl, this.localPath, this.message});

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width * 0.65;
    final Widget img;
    if (localPath != null && !kIsWeb) {
      img = Image.file(
        File(localPath!),
        width: maxWidth,
        height: 200,
        fit: BoxFit.cover,
      );
    } else if (imageUrl != null) {
      final cacheW = (maxWidth * MediaQuery.devicePixelRatioOf(context)).round().clamp(300, 1200);
      img = cachedImage(
        imageUrl!,
        width: maxWidth,
        height: 200,
        cacheWidth: cacheW,
        gaplessPlayback: true,
        fit: BoxFit.cover,
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return SizedBox(
            width: maxWidth,
            height: 160,
            child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        },
        errorBuilder: (_, __, ___) => SizedBox(
          width: maxWidth,
          height: 110,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined, color: context.tg.sub, size: 28),
                const SizedBox(height: 4),
                Text('Image unavailable', style: tgStyle(12, color: context.tg.sub)),
              ],
            ),
          ),
        ),
      );
    } else {
      return const SizedBox.shrink();
    }

    return GestureDetector(
      onTap: imageUrl == null && (localPath == null || kIsWeb)
          ? null
          : () => openChatPhoto(context, message: message, imageUrl: imageUrl, localPath: localPath),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: img,
      ),
    );
  }
}
