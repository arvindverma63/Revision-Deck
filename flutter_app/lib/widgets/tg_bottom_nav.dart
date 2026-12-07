import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_theme.dart';

class TgNavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final ValueListenable<int>? badge;

  const TgNavItem({required this.icon, required this.activeIcon, required this.label, this.badge});
}

/// Telegram-style bottom navigation: soft shadow, animated pill indicator, filled active icon, badges.
class TgBottomNav extends StatelessWidget {
  final List<TgNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const TgBottomNav({super.key, required this.items, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: c.isDark ? Border(top: BorderSide(color: c.divider, width: 0.7)) : null,
        boxShadow: c.isDark
            ? null
            : [
                BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, -4)),
                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 1, offset: const Offset(0, -0.5)),
              ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _NavButton(
                    item: items[i],
                    selected: i == currentIndex,
                    onTap: () {
                      if (i != currentIndex) HapticFeedback.selectionClick();
                      onTap(i);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final TgNavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _NavButton({required this.item, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const duration = Duration(milliseconds: 260);
    final color = selected ? kPrimary : context.tg.sub;

    Widget icon = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, anim) => ScaleTransition(
        scale: Tween(begin: 0.7, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: Icon(
        selected ? item.activeIcon : item.icon,
        key: ValueKey(selected),
        size: 24,
        color: color,
      ),
    );

    if (item.badge != null) {
      icon = ValueListenableBuilder<int>(
        valueListenable: item.badge!,
        builder: (_, count, child) => Badge(
          isLabelVisible: count > 0,
          backgroundColor: kDanger,
          textStyle: tgStyle(10.5, w: FontWeight.w600, color: Colors.white),
          offset: const Offset(8, -6),
          label: Text(count > 99 ? '99+' : '$count'),
          child: child,
        ),
        child: icon,
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightShape: BoxShape.circle,
        splashColor: kPrimary.withValues(alpha: 0.08),
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: selected ? 58 : 40,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? kPrimary.withValues(alpha: 0.12) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: icon,
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: duration,
              style: tgStyle(11.5, w: selected ? FontWeight.w600 : FontWeight.w500, color: color),
              child: Text(item.label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps every tab alive like IndexedStack, but cross-fades between them.
class FadeIndexedStack extends StatelessWidget {
  final int index;
  final List<Widget> children;

  const FadeIndexedStack({super.key, required this.index, required this.children});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          IgnorePointer(
            ignoring: i != index,
            // The fade sits outside TickerMode so the outgoing tab can finish fading before its tickers pause.
            child: AnimatedOpacity(
              opacity: i == index ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: TickerMode(
                enabled: i == index,
                child: ExcludeSemantics(excluding: i != index, child: children[i]),
              ),
            ),
          ),
      ],
    );
  }
}
