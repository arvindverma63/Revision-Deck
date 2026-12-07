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

/// Telegram-style floating Liquid Glass bottom navigation with a smooth sliding droplet pill.
class TgBottomNav extends StatelessWidget {
  final List<TgNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const TgBottomNav({super.key, required this.items, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final count = items.length;
    final alignX = count <= 1 ? 0.0 : -1.0 + (2.0 * currentIndex / (count - 1));

    return SafeArea(
      top: false,
      child: TgGlass(
        radius: 30,
        blur: 22,
        height: 60,
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        padding: const EdgeInsets.all(4),
        gradientColors: c.isDark
            ? [
                const Color(0xFF1F2B38).withValues(alpha: 0.78),
                const Color(0xFF141E28).withValues(alpha: 0.72),
              ]
            : [
                Colors.white.withValues(alpha: 0.78),
                const Color(0xFFF0F7FF).withValues(alpha: 0.68),
              ],
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                alignment: Alignment(alignX, 0),
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: FractionallySizedBox(
                  widthFactor: 1 / count,
                  heightFactor: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: c.isDark
                            ? [
                                Colors.white.withValues(alpha: 0.14),
                                Colors.white.withValues(alpha: 0.06),
                              ]
                            : [
                                kPrimary.withValues(alpha: 0.15),
                                const Color(0xFF5BB6F5).withValues(alpha: 0.08),
                              ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < count; i++)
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
          ],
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
    final color = selected ? kPrimary : c.text.withValues(alpha: 0.64);

    Widget icon = AnimatedScale(
      scale: selected ? 1.06 : 1.0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutBack,
      child: Icon(
        selected ? item.activeIcon : item.icon,
        size: 22,
        color: color,
      ),
    );

    if (item.badge != null) {
      icon = ValueListenableBuilder<int>(
        valueListenable: item.badge!,
        builder: (_, count, child) => Badge(
          isLabelVisible: count > 0,
          backgroundColor: kDanger,
          textStyle: tgStyle(9.5, w: FontWeight.w600, color: Colors.white),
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
        radius: 30,
        highlightShape: BoxShape.circle,
        splashColor: kPrimary.withValues(alpha: 0.08),
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(height: 2),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: tgStyle(
                10.5,
                w: selected ? FontWeight.w600 : FontWeight.w500,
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
