import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_theme.dart';
import 'tg_widgets.dart';

class TgNavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final ValueListenable<int>? badge;

  const TgNavItem({required this.icon, required this.activeIcon, required this.label, this.badge});
}

/// Compact Telegram-style glassy water bottom navigation bar.
class TgBottomNav extends StatelessWidget {
  final List<TgNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const TgBottomNav({super.key, required this.items, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      color: c.bg,
      child: SafeArea(
        top: false,
        child: TgGlass(
          radius: 26,
          blur: 16,
          height: 58,
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          padding: const EdgeInsets.symmetric(horizontal: 6),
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
    const duration = Duration(milliseconds: 240);
    final c = context.tg;
    final color = selected ? kPrimary : c.sub;

    Widget icon = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, anim) => ScaleTransition(
        scale: Tween(begin: 0.78, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: Icon(
        selected ? item.activeIcon : item.icon,
        key: ValueKey(selected),
        size: 21,
        color: color,
      ),
    );

    if (item.badge != null) {
      icon = ValueListenableBuilder<int>(
        valueListenable: item.badge!,
        builder: (_, count, child) => Badge(
          isLabelVisible: count > 0,
          backgroundColor: kDanger,
          textStyle: tgStyle(10, w: FontWeight.w600, color: Colors.white),
          offset: const Offset(7, -5),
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
        radius: 32,
        highlightShape: BoxShape.circle,
        splashColor: kPrimary.withValues(alpha: 0.08),
        highlightColor: Colors.transparent,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: c.isDark
                        ? [
                            kPrimary.withValues(alpha: 0.28),
                            const Color(0xFF5BB6F5).withValues(alpha: 0.14),
                          ]
                        : [
                            const Color(0xFF69BEFF).withValues(alpha: 0.22),
                            kPrimary.withValues(alpha: 0.11),
                          ],
                  )
                : null,
            border: selected
                ? Border.all(
                    color: kPrimary.withValues(alpha: c.isDark ? 0.35 : 0.22),
                    width: 0.8,
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: duration,
                style: tgStyle(10.5, w: selected ? FontWeight.w600 : FontWeight.w500, color: color),
                child: Text(item.label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
              ),
            ],
          ),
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
