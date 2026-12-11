import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai_core/ai_core.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../features/chats/application/chat_providers.dart';
import '../../features/chats/application/delivery_receipts.dart';
import '../../features/notifications/application/notification_providers.dart';
import '../../features/notifications/application/channel_topics.dart';
import '../../features/notifications/application/push_controller.dart';
import '../../shared/widgets/widgets.dart';

/// Pantalla principal (Home): las 5 secciones con navegación inferior en
/// teléfonos y riel lateral en tablets. Cada pestaña conserva su estado.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const destinations = [
    ZyncDestination(
      icon: Icons.chat_bubble_outline_rounded,
      selectedIcon: Icons.chat_bubble_rounded,
      label: 'Chats',
    ),
    ZyncDestination(
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
      label: 'Contactos',
    ),
    ZyncDestination(
      icon: Icons.amp_stories_outlined,
      selectedIcon: Icons.amp_stories_rounded,
      label: 'Historias',
    ),
    ZyncDestination(
      icon: Icons.notifications_none_rounded,
      selectedIcon: Icons.notifications_rounded,
      label: 'Actividad',
    ),
    ZyncDestination(
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
      label: 'Perfil',
    ),
  ];

  static const activityIndex = 3;

  /// Tocar la pestaña activa vuelve a su pantalla raíz.
  void _select(int index) => navigationShell.goBranch(
    index,
    initialLocation: index == navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Confirma la entrega de mensajes mientras la app está abierta.
    ref
      ..watch(deliveryReceiptsProvider)
      // Notificaciones push mientras hay sesión.
      ..watch(pushControllerProvider)
      ..watch(channelTopicObserverProvider)
      // Aprendizaje del asistente (solo si el usuario lo activó).
      ..watch(aiLearningObserverProvider);
    final unreadChats = ref.watch(unreadChatsCountProvider);
    final unreadActivity = ref.watch(unreadActivityCountProvider);
    final items = [
      for (final (i, d) in destinations.indexed)
        switch (i) {
          0 => d.withBadge(unreadChats),
          activityIndex => d.withBadge(unreadActivity),
          _ => d,
        },
    ];
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: ZyncMark(size: 36),
              ),
              destinations: [
                for (final d in items)
                  NavigationRailDestination(
                    icon: Badge.count(
                      count: d.badgeCount,
                      isLabelVisible: d.badgeCount > 0,
                      backgroundColor: AppColors.lime,
                      textColor: AppColors.onLime,
                      child: Icon(d.icon),
                    ),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1, color: AppColors.greyDark),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: ZyncNavigationBar(
        destinations: items,
        selectedIndex: navigationShell.currentIndex,
        onSelected: _select,
      ),
    );
  }
}
