import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/activity/presentation/activity_screen.dart';
import '../../features/chats/presentation/chats_screen.dart';
import '../../features/contacts/presentation/contacts_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../../features/stories/presentation/stories_screen.dart';
import '../shell/home_shell.dart';
import 'app_routes.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Router de la app. En la Etapa 3 se añaden login/registro y la
/// redirección según la sesión.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) =>
            SplashScreen(onFinished: () => context.go(AppRoutes.chats)),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(navigationShell: shell),
        branches: [
          _tab(AppRoutes.chats, const ChatsScreen()),
          _tab(AppRoutes.contacts, const ContactsScreen()),
          _tab(AppRoutes.stories, const StoriesScreen()),
          _tab(AppRoutes.activity, const ActivityScreen()),
          _tab(AppRoutes.profile, const ProfileScreen()),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

StatefulShellBranch _tab(String path, Widget screen) => StatefulShellBranch(
  routes: [
    GoRoute(
      path: path,
      pageBuilder: (context, state) => NoTransitionPage(child: screen),
    ),
  ],
);
