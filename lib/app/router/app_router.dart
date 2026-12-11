import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai_core/presentation/ai_settings_screen.dart';
import '../../ai_core/presentation/assistant_screen.dart';
import '../../ai_core/presentation/memories_screen.dart';
import '../../features/activity/presentation/activity_screen.dart';
import '../../features/auth/application/session.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/chats/presentation/chat_screen.dart';
import '../../features/chats/presentation/chat_search_screen.dart';
import '../../features/chats/presentation/chats_screen.dart';
import '../../features/chats/presentation/new_chat_screen.dart';
import '../../features/chats/presentation/starred_messages_screen.dart';
import '../../features/chats/domain/chat.dart';
import '../../features/chats/presentation/groups/add_members_screen.dart';
import '../../features/chats/presentation/groups/chat_info_screen.dart';
import '../../features/chats/presentation/groups/create_group_screen.dart';
import '../../features/chats/presentation/groups/edit_group_screen.dart';
import '../../features/chats/presentation/groups/explore_channels_screen.dart';
import '../../features/contacts/presentation/add_contact_screen.dart';
import '../../features/contacts/presentation/contacts_screen.dart';
import '../../features/profile/presentation/complete_profile_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/user_profile_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../../features/stories/presentation/stories_screen.dart';
import '../../features/stories/presentation/story_composer_screen.dart';
import '../../features/stories/presentation/story_viewer_screen.dart';
import '../shell/home_shell.dart';
import 'app_routes.dart';
import 'session_redirect.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// `true` cuando terminó la animación del splash.
class SplashDone extends Notifier<bool> {
  @override
  bool build() => false;

  void finish() => state = true;
}

final splashDoneProvider = NotifierProvider<SplashDone, bool>(SplashDone.new);

final routerProvider = Provider<GoRouter>((ref) {
  // El router no se recrea: se re-evalúa la redirección cuando cambian la
  // sesión o el splash.
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(sessionProvider, (_, _) => refresh.value++)
    ..listen(splashDoneProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => sessionRedirect(
      session: ref.read(sessionProvider),
      location: state.matchedLocation,
      splashDone: ref.read(splashDoneProvider),
    ),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => SplashScreen(
          onFinished: () => ref.read(splashDoneProvider.notifier).finish(),
        ),
      ),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: AppRoutes.register,
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.completeProfile,
        builder: (_, _) => const CompleteProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'ai',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, _) => const AiSettingsScreen(),
            routes: [_modal('memories', const MemoriesScreen())],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.assistant,
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, _) => const AssistantScreen(),
      ),
      GoRoute(
        path: '/chat/:chatId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, state) =>
            ChatScreen(chatId: state.pathParameters['chatId']!),
        routes: [
          GoRoute(
            path: 'search',
            builder: (_, state) =>
                ChatSearchScreen(chatId: state.pathParameters['chatId']!),
          ),
          GoRoute(
            path: 'info',
            builder: (_, state) =>
                ChatInfoScreen(chatId: state.pathParameters['chatId']!),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, state) =>
                    EditGroupScreen(chatId: state.pathParameters['chatId']!),
              ),
              GoRoute(
                path: 'add',
                builder: (_, state) =>
                    AddMembersScreen(chatId: state.pathParameters['chatId']!),
              ),
            ],
          ),
        ],
      ),
      // Fuera de la pestaña: se abre también desde perfiles y chats sin
      // cambiar de pestaña por debajo.
      GoRoute(
        path: '/stories/view/:authorId',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, state) => MaterialPage(
          fullscreenDialog: true,
          child: StoryViewerScreen(authorId: state.pathParameters['authorId']!),
        ),
      ),
      GoRoute(
        path: '/user/:uid',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, state) =>
            UserProfileScreen(uid: state.pathParameters['uid']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(navigationShell: shell),
        branches: [
          _tab(
            AppRoutes.chats,
            const ChatsScreen(),
            routes: [
              GoRoute(
                path: 'new',
                parentNavigatorKey: rootNavigatorKey,
                builder: (_, _) => const NewChatScreen(),
                routes: [
                  GoRoute(
                    path: 'group',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, _) =>
                        const CreateGroupScreen(type: ChatType.group),
                  ),
                  GoRoute(
                    path: 'channel',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, _) =>
                        const CreateGroupScreen(type: ChatType.channel),
                  ),
                ],
              ),
              _modal('channels', const ExploreChannelsScreen()),
              _modal('archived', const ArchivedChatsScreen()),
              _modal('starred', const StarredMessagesScreen()),
            ],
          ),
          _tab(
            AppRoutes.contacts,
            const ContactsScreen(),
            routes: [_modal('add', const AddContactScreen())],
          ),
          _tab(
            AppRoutes.stories,
            const StoriesScreen(),
            routes: [
              _modal('new/text', const StoryComposerScreen()),
              GoRoute(
                path: 'new/image',
                parentNavigatorKey: rootNavigatorKey,
                builder: (_, state) => switch (state.extra) {
                  final File image => StoryComposerScreen(image: image),
                  // Sin imagen (p. ej. al restaurar la ruta): historia de texto.
                  _ => const StoryComposerScreen(),
                },
              ),
            ],
          ),
          _tab(AppRoutes.activity, const ActivityScreen()),
          _tab(
            AppRoutes.profile,
            const ProfileScreen(),
            routes: [
              GoRoute(
                path: 'edit',
                parentNavigatorKey: rootNavigatorKey,
                builder: (_, _) => const EditProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

StatefulShellBranch _tab(
  String path,
  Widget screen, {
  List<RouteBase> routes = const [],
}) => StatefulShellBranch(
  routes: [
    GoRoute(
      path: path,
      pageBuilder: (context, state) => NoTransitionPage(child: screen),
      routes: routes,
    ),
  ],
);

/// Pantalla secundaria a pantalla completa (sin barra de navegación).
GoRoute _modal(String path, Widget screen) => GoRoute(
  path: path,
  parentNavigatorKey: rootNavigatorKey,
  builder: (_, _) => screen,
);
