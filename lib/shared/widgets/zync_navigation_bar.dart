import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import 'count_badge.dart';

class ZyncDestination {
  const ZyncDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badgeCount;

  ZyncDestination withBadge(int count) => ZyncDestination(
    icon: icon,
    selectedIcon: selectedIcon,
    label: label,
    badgeCount: count,
  );
}

/// Navegación inferior: indicador tipo píldora lima con halo sutil que se
/// desliza a la pestaña activa.
class ZyncNavigationBar extends StatelessWidget {
  const ZyncNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<ZyncDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const height = 68.0;

  @override
  Widget build(BuildContext context) {
    final duration = AppDurations.of(context, AppDurations.normal);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.black,
        border: Border(top: BorderSide(color: AppColors.greyDark)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / destinations.length;
              const pillWidth = 56.0;
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: duration,
                    curve: AppCurves.emphasized,
                    top: 8,
                    left:
                        itemWidth * selectedIndex + (itemWidth - pillWidth) / 2,
                    width: pillWidth,
                    height: 32,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.limeSoft,
                        borderRadius: AppRadius.pill,
                        boxShadow: AppGlow.lime(intensity: 0.45),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < destinations.length; i++)
                        Expanded(
                          child: _Item(
                            destination: destinations[i],
                            selected: i == selectedIndex,
                            index: i,
                            total: destinations.length,
                            duration: duration,
                            onTap: () {
                              if (i != selectedIndex) {
                                HapticFeedback.selectionClick();
                              }
                              onSelected(i);
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.destination,
    required this.selected,
    required this.index,
    required this.total,
    required this.duration,
    required this.onTap,
  });

  final ZyncDestination destination;
  final bool selected;
  final int index;
  final int total;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.lime : AppColors.greyLight;
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${destination.label}, pestaña ${index + 1} de $total'
          '${destination.badgeCount > 0 ? ', ${destination.badgeCount} nuevas' : ''}',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightShape: BoxShape.rectangle,
        containedInkWell: false,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 32,
              width: 56,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: duration,
                    child: Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      key: ValueKey(selected),
                      color: color,
                      size: 24,
                    ),
                  ),
                  if (destination.badgeCount > 0)
                    Positioned(
                      top: -2,
                      right: 4,
                      child: CountBadge(count: destination.badgeCount),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AnimatedDefaultTextStyle(
              duration: duration,
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
              child: Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
