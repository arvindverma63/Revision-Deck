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

/// Telegram-style floating Liquid Glass bottom navigation with a smooth sliding droplet pill.
class TgBottomNav extends StatelessWidget {
  final List<TgNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const TgBottomNav({super.key, required this.items, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    // Docked bar: solid surface with a hairline on top, so it never covers content.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.divider, width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: context.density.s(66),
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
    final c = context.tg;
    final color = selected ? kPrimary : c.sub;

    Widget icon = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: 56,
      height: context.density.s(30),
      decoration: BoxDecoration(
        color: selected ? kPrimary.withValues(alpha: c.isDark ? 0.22 : 0.11) : Colors.transparent,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Icon(selected ? item.activeIcon : item.icon, size: 22, color: color),
    );

    if (item.badge != null) {
      icon = ValueListenableBuilder<int>(
        valueListenable: item.badge!,
        builder: (_, count, child) => Badge(
          isLabelVisible: count > 0,
          backgroundColor: kDanger,
          textStyle: tgStyle(9.5, w: FontWeight.w600, color: Colors.white),
          offset: const Offset(-8, -2),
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
        radius: 30,
        highlightShape: BoxShape.circle,
        splashColor: kPrimary.withValues(alpha: 0.08),
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            SizedBox(height: context.density.isCompact ? 2 : 4),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: tgStyle(
                11.5,
                w: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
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
