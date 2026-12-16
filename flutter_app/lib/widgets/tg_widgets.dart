import 'dart:ui';
import 'package:flutter/material.dart';
import 'cached_image.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_theme.dart';
import 'animations.dart';

// ─── Avatar ──────────────────────────────────────────────────────────────────
class TgAvatar extends StatelessWidget {
  final String name;
  final double size;
  final List<Color>? colors;
  final String? label;
  final IconData? icon;
  final bool square;
  final String? imageUrl;
  final bool hasStory;
  final bool storySeen;
  final VoidCallback? onTap;

  const TgAvatar({
    super.key,
    required this.name,
    this.size = 52,
    this.colors,
    this.label,
    this.icon,
    this.square = false,
    this.imageUrl,
    this.hasStory = false,
    this.storySeen = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = label ?? initials(name);
    final fontSize = size * (text.length > 2 ? 0.28 : 0.38);
    final hasImg = imageUrl != null && imageUrl!.trim().isNotEmpty;
    final radius = square ? BorderRadius.circular(size * 0.28) : null;

    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors ?? avatarColors(name),
        ),
      ),
      child: icon != null
          ? Icon(icon, color: Colors.white, size: size * 0.5)
          : Text(text, style: tgStyle(fontSize, w: FontWeight.w500, color: Colors.white)),
    );

    final cachePx = (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(64, 512);
    Widget avatar = hasImg
        ? SizedBox(
            width: size,
            height: size,
            child: ClipRRect(
              borderRadius: square ? BorderRadius.circular(size * 0.28) : BorderRadius.circular(size),
              child: cachedImage(
                imageUrl!,
                width: size,
                height: size,
                cacheWidth: cachePx,
                cacheHeight: cachePx,
                gaplessPlayback: true,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
            ),
          )
        : fallback;

    if (hasStory && !square) {
      final c = context.tg;
      final ringWidth = size >= 56 ? 2.6 : 2.2;
      final gap = size >= 56 ? 2.5 : 2.0;
      avatar = Container(
        padding: EdgeInsets.all(ringWidth),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: storySeen
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF4CA5FF), Color(0xFF34C759)],
                ),
          color: storySeen ? c.divider : null,
        ),
        child: Container(
          padding: EdgeInsets.all(gap),
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.surface),
          child: avatar,
        ),
      );
    }

    if (onTap == null) return avatar;
    return GestureDetector(onTap: onTap, child: avatar);
  }
}

// ─── Brand ───────────────────────────────────────────────────────────────────
/// The real app icon (assets/icon/app_icon.png), used on splash, sign-in and About.
class TgBrandLogo extends StatelessWidget {
  final double size;
  const TgBrandLogo({super.key, this.size = 96});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.24),
        boxShadow: [
          BoxShadow(color: const Color(0xFF0B2A5B).withValues(alpha: 0.18), blurRadius: size * 0.25, offset: Offset(0, size * 0.08)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        // The PNG has a transparent margin around its rounded tile; scale it up slightly to fill.
        child: Transform.scale(
          scale: 1.22,
          child: Image.asset('assets/icon/app_icon.png', width: size, height: size, fit: BoxFit.cover,
              filterQuality: FilterQuality.medium),
        ),
      ),
    );
  }
}

// ─── Chat-list style row ─────────────────────────────────────────────────────
class TgListRow extends StatelessWidget {
  final Widget leading;
  final String title;
  final IconData? titleIcon;
  final Widget? titleBadge;
  final String? subtitle;
  final Widget? subtitleWidget;
  final String? meta;
  final Color? metaColor;
  final Widget? trailing;
  final Widget? trailingCenter;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showDivider;

  const TgListRow({
    super.key,
    required this.leading,
    required this.title,
    this.titleIcon,
    this.titleBadge,
    this.subtitle,
    this.subtitleWidget,
    this.meta,
    this.metaColor,
    this.trailing,
    this.trailingCenter,
    this.onTap,
    this.onLongPress,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final d = context.density;
    final rowHeight = d.s(72);
    return Material(
      color: c.surface,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          height: rowHeight,
          child: Row(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: d.s(12)),
                // Shrinks large avatars to fit shorter compact rows.
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: rowHeight - 12),
                  child: FittedBox(fit: BoxFit.scaleDown, child: leading),
                ),
              ),
              Expanded(
                child: Container(
                  height: rowHeight,
                  padding: const EdgeInsets.only(right: 14),
                  decoration: BoxDecoration(
                    border: showDivider
                        ? Border(bottom: BorderSide(color: c.divider, width: 0.7))
                        : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (titleIcon != null) ...[
                                  Icon(titleIcon, size: 16, color: c.text),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tgStyle(16, w: FontWeight.w500, color: c.text),
                                  ),
                                ),
                                if (titleBadge != null) ...[const SizedBox(width: 6), titleBadge!],
                                const Spacer(),
                                if (meta != null) ...[
                                  const SizedBox(width: 8),
                                  Text(meta!, style: tgStyle(13, color: metaColor ?? c.sub)),
                                ],
                              ],
                            ),
                            SizedBox(height: d.isCompact ? 2 : 4),
                            Row(
                              children: [
                                Expanded(
                                  child: subtitleWidget ??
                                      Text(
                                        subtitle ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tgStyle(15, color: c.sub),
                                      ),
                                ),
                                if (trailing != null) ...[
                                  const SizedBox(width: 8),
                                  trailing!,
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (trailingCenter != null) ...[
                        const SizedBox(width: 8),
                        trailingCenter!,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TgBadge extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const TgBadge(this.text, {super.key, this.color = kPrimary, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: Colors.white),
            const SizedBox(width: 2),
          ],
          Text(text, style: tgStyle(13, w: FontWeight.w500, color: Colors.white)),
        ],
      ),
    );
  }
}

// ─── Settings-style sections ─────────────────────────────────────────────────
class TgSectionHeader extends StatelessWidget {
  final String title;
  final Color color;
  const TgSectionHeader(this.title, {super.key, this.color = kPrimary});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, context.density.s(14), 20, context.density.s(8)),
        child: Text(
          title.toUpperCase(),
          style: tgStyle(12.5, w: FontWeight.w700, color: color == kPrimary ? context.tg.sub : color, letterSpacing: 0.7),
        ),
      );
}

/// Grouped settings block: small caps header above a rounded, outlined card.
class TgSection extends StatelessWidget {
  final List<Widget> children;
  final String? header;

  const TgSection({super.key, required this.children, this.header});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null) TgSectionHeader(header!) else const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.divider),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ],
      ),
    );
  }
}

class TgFootnote extends StatelessWidget {
  final String text;
  const TgFootnote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Text(text, style: tgStyle(14, color: context.tg.sub, height: 1.35)),
      );
}

class TgSettingsRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool showDivider;
  final bool chevron;

  const TgSettingsRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.showDivider = true,
    this.chevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final d = context.density;
    final color = danger ? kDanger : c.text;
    final iconBox = d.s(36);
    final textLeft = icon != null ? 14 + iconBox + 14 : 16.0;
    final tint = danger ? kDanger : kPrimary;
    final minHeight = d.s(subtitle != null ? 64 : 54);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        width: iconBox,
                        height: iconBox,
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: c.isDark ? 0.2 : 0.09),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, size: d.s(20), color: tint),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: d.s(8)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: tgStyle(15.5, w: FontWeight.w500, color: color)),
                            if (subtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(subtitle!, style: tgStyle(13.5, color: c.sub)),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (value != null) ...[
                      const SizedBox(width: 12),
                      Text(value!, style: tgStyle(15, w: FontWeight.w600, color: kPrimary)),
                    ],
                    if (trailing != null) ...[const SizedBox(width: 12), trailing!],
                    if (chevron) Icon(Icons.chevron_right, color: c.hint, size: 22),
                  ],
                ),
              ),
            ),
            if (showDivider)
              Positioned(
                left: textLeft,
                right: 0,
                bottom: 0,
                child: Container(height: 0.7, color: c.divider),
              ),
          ],
        ),
      ),
    );
  }
}

class TgPickerField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const TgPickerField({super.key, required this.label, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: Icon(Icons.arrow_drop_down, color: context.tg.sub),
          suffixIconConstraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        ),
        child: Text(value, style: tgStyle(16)),
      ),
    );
  }
}

// ─── States ──────────────────────────────────────────────────────────────────
class TgEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color color;

  const TgEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.color = kPrimary,
  });

  @override
  Widget build(BuildContext context) {
    // Scrolls instead of overflowing when the space is short (e.g. a tab under a tall header).
    // SingleChildScrollView keeps intrinsic sizing, so this also works inside SliverFillRemaining.
    return Center(
      child: SingleChildScrollView(
      child: FadeSlideIn(
        child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopIn(
              delay: const Duration(milliseconds: 60),
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: Icon(icon, size: 44, color: color),
              ),
            ),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: tgStyle(18, w: FontWeight.w500)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!, textAlign: TextAlign.center, style: tgStyle(15, color: context.tg.sub, height: 1.35)),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 28)),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
        ),
      ),
      ),
    );
  }
}

/// Fills the viewport but stays scrollable, so pull-to-refresh works on empty/error states.
class TgScrollFill extends StatelessWidget {
  final Widget child;
  const TgScrollFill({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(constraints: BoxConstraints(minHeight: c.maxHeight), child: child),
      ),
    );
  }
}

class TgSkeletonList extends StatelessWidget {
  final int count;
  final bool square;
  const TgSkeletonList({super.key, this.count = 8, this.square = false});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(h / 2)),
        );
    return Shimmer.fromColors(
      baseColor: c.isDark ? const Color(0xFF25303C) : const Color(0xFFECECEC),
      highlightColor: c.isDark ? const Color(0xFF2E3C4B) : const Color(0xFFF7F7F7),
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        itemBuilder: (_, i) => SizedBox(
          height: context.density.s(72),
          child: Row(
            children: [
              const SizedBox(width: 12),
              Container(
                width: context.density.s(52),
                height: context.density.s(52),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: square ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: square ? BorderRadius.circular(14) : null,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(i.isEven ? 150 : 110, 13),
                  const SizedBox(height: 10),
                  bar(i.isEven ? 210 : 180, 11),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Width reserved for the profile-photo button that leads each main tab's app bar.
const kProfileLeadingWidth = 52.0;

// ─── Searchable app bar ──────────────────────────────────────────────────────
class TgSearchAppBar extends StatefulWidget implements PreferredSizeWidget {
  final String title;
  final String hint;
  final ValueChanged<String> onSearch;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;

  const TgSearchAppBar({
    super.key,
    required this.title,
    required this.onSearch,
    this.hint = 'Search',
    this.actions = const [],
    this.bottom,
    this.leading,
  });

  @override
  Size get preferredSize => Size.fromHeight(
      TgDensity(ThemeController.density.value).toolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  State<TgSearchAppBar> createState() => _TgSearchAppBarState();
}

class _TgSearchAppBarState extends State<TgSearchAppBar> {
  final _controller = TextEditingController();
  bool _searching = false;

  void _close() {
    setState(() => _searching = false);
    _controller.clear();
    widget.onSearch('');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppBar(
        automaticallyImplyLeading: false,
        leading: _searching
            ? IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Close search', onPressed: _close)
            : widget.leading,
        leadingWidth: !_searching && widget.leading != null ? kProfileLeadingWidth : null,
        titleSpacing: !_searching && widget.leading != null ? 4 : null,
        title: _searching
            ? TextField(
                controller: _controller,
                autofocus: true,
                style: tgStyle(17, color: context.tg.text),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  hintStyle: tgStyle(17, color: context.tg.hint),
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onChanged: (v) {
                  setState(() {});
                  widget.onSearch(v);
                },
              )
            : Text(widget.title),
        actions: _searching
            ? [
                if (_controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Clear',
                    onPressed: () {
                      _controller.clear();
                      setState(() {});
                      widget.onSearch('');
                    },
                  ),
              ]
            : [
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: 'Search',
                  onPressed: () => setState(() => _searching = true),
                ),
                ...widget.actions,
              ],
        bottom: widget.bottom,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

// ─── Sheets, dialogs, snackbars ──────────────────────────────────────────────
class TgSheetHandle extends StatelessWidget {
  const TgSheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.only(top: 8, bottom: 6),
          width: 36,
          height: 4,
          decoration: BoxDecoration(color: context.tg.divider, borderRadius: BorderRadius.circular(2)),
        ),
      );
}

Future<T?> showTgPicker<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required T selected,
  String Function(T)? labelOf,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TgSheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(title, style: tgStyle(17, w: FontWeight.w500)),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: options.map((o) {
                final isSel = o == selected;
                return InkWell(
                  onTap: () => Navigator.pop(ctx, o),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: ctx.density.s(13)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            labelOf?.call(o) ?? '$o',
                            style: tgStyle(16, color: isSel ? kPrimary : ctx.tg.text),
                          ),
                        ),
                        if (isSel) const Icon(Icons.check, color: kPrimary, size: 22),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class TgAction {
  final IconData icon;
  final String label;
  final String? subtitle;
  final bool danger;
  final VoidCallback onTap;
  const TgAction(this.icon, this.label, this.onTap, {this.danger = false, this.subtitle});
}

/// [header] is built inside the sheet (above the title), e.g. a reaction bar; its context can pop the sheet.
Future<void> showTgActions(
  BuildContext context, {
  String? title,
  required List<TgAction> actions,
  Widget Function(BuildContext sheetContext)? header,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TgSheetHandle(),
          if (header != null) header(ctx),
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: tgStyle(15, w: FontWeight.w500, color: ctx.tg.sub)),
            ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: actions.map((a) => InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        a.onTap();
                      },
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: 20, vertical: ctx.density.s(a.subtitle != null ? 11 : 14)),
                        child: Row(
                          children: [
                            if (a.subtitle != null)
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: (a.danger ? kDanger : kPrimary).withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(a.icon, color: a.danger ? kDanger : kPrimary, size: 22),
                              )
                            else
                              Icon(a.icon, color: a.danger ? kDanger : ctx.tg.sub, size: 24),
                            SizedBox(width: a.subtitle != null ? 16 : 28),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(a.label,
                                      style: tgStyle(16,
                                          w: a.subtitle != null ? FontWeight.w500 : FontWeight.w400,
                                          color: a.danger ? kDanger : ctx.tg.text)),
                                  if (a.subtitle != null) ...[
                                    const SizedBox(height: 2),
                                    Text(a.subtitle!, style: tgStyle(13.5, color: ctx.tg.sub, height: 1.3)),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    )).toList(),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<bool> confirmTg(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'OK',
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message, style: tgStyle(16, color: ctx.tg.text, height: 1.35)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: danger ? kDanger : kPrimary),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> promptTgText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  TextCapitalization capitalization = TextCapitalization.sentences,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: capitalization,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
      ],
    ),
  );
}

/// Public website (help, legal pages). Paths like '/faq', '/privacy', '/contact?topic=account'.
const kWebsiteUrl = 'https://revision.fakepicker.com';

Future<void> openWebsitePage(BuildContext context, String path) async {
  final ok = await launchUrl(Uri.parse('$kWebsiteUrl$path'), mode: LaunchMode.externalApplication)
      .catchError((_) => false);
  if (!ok && context.mounted) showTgSnack(context, 'Could not open $kWebsiteUrl$path');
}

void showTgSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class TgInlineError extends StatelessWidget {
  final String message;
  const TgInlineError(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kDanger.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: kDanger.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: kDanger, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: tgStyle(14, color: context.tg.text, height: 1.35))),
        ],
      ),
    );
  }
}

// ─── Liquid / Glassy water surface ───────────────────────────────────────────
class TgGlass extends StatelessWidget {
  final Widget child;
  final double radius;
  final double blur;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? height;
  final double? width;
  final bool darkOverlay;
  final List<Color>? gradientColors;
  final Color? borderColor;

  const TgGlass({
    super.key,
    required this.child,
    this.radius = 22,
    this.blur = 14,
    this.padding,
    this.margin,
    this.height,
    this.width,
    this.darkOverlay = false,
    this.gradientColors,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final colors = gradientColors ??
        (darkOverlay
            ? [
                Colors.black.withValues(alpha: 0.34),
                const Color(0xFF0E1D2B).withValues(alpha: 0.24),
              ]
            : c.isDark
                ? [
                    const Color(0xFF223140).withValues(alpha: 0.78),
                    const Color(0xFF17232F).withValues(alpha: 0.66),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.84),
                    const Color(0xFFE7F4FF).withValues(alpha: 0.70),
                  ]);

    final rim = borderColor ??
        (darkOverlay
            ? Colors.white.withValues(alpha: 0.24)
            : c.isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.90));

    return Container(
      margin: margin,
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: (darkOverlay || c.isDark)
                ? Colors.black.withValues(alpha: 0.24)
                : const Color(0xFF1E5D94).withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: rim, width: 0.85),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
