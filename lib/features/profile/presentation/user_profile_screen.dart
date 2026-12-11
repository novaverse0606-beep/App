import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_labels.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../chats/application/chat_providers.dart';
import '../../contacts/application/contacts_providers.dart';
import '../../presence/application/presence_providers.dart';
import '../../stories/application/story_providers.dart';
import '../application/profile_providers.dart';
import '../domain/app_user.dart';

/// Perfil público de otra persona: mensaje, contacto e historias.
class UserProfileScreen extends ConsumerWidget {
  const UserProfileScreen({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(userProvider(uid));
    return Scaffold(
      appBar: AppBar(),
      body: userAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorState(
          message: 'No se pudo cargar el perfil.',
          onRetry: () => ref.invalidate(userProvider(uid)),
        ),
        data: (user) => user == null
            ? const EmptyState(
                icon: Icons.person_off_outlined,
                title: 'Usuario no disponible',
                message: 'Esta cuenta ya no existe.',
              )
            : _ProfileBody(user: user),
      ),
    );
  }
}

class _ProfileBody extends ConsumerStatefulWidget {
  const _ProfileBody({required this.user});

  final AppUser user;

  @override
  ConsumerState<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends ConsumerState<_ProfileBody> {
  bool _busy = false;

  AppUser get user => widget.user;

  Future<void> _message() async {
    setState(() => _busy = true);
    final result = await ref
        .read(chatRepositoryProvider)
        .openDirectChat(ref.read(currentUidProvider), user.uid);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Ok(:final value):
        unawaited(context.push(AppRoutes.chat(value)));
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  Future<void> _toggleContact({required bool isContact}) async {
    if (isContact) {
      final ok = await showConfirmDialog(
        context,
        title: 'Quitar de contactos',
        message:
            '${user.displayName} dejará de ver las historias que compartas '
            'con tus contactos a partir de ahora.',
        confirmLabel: 'Quitar',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    final repo = ref.read(contactsRepositoryProvider);
    final me = ref.read(currentUidProvider);
    final result = isContact
        ? await repo.removeContact(me, user.uid)
        : await repo.addContact(me, user.uid);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Ok():
        context.showSnack(
          isContact ? 'Contacto eliminado' : 'Agregado a contactos',
        );
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final me = ref.watch(currentUidProvider);
    final isMe = me == user.uid;
    final isContact = ref.watch(contactIdsProvider).contains(user.uid);
    final presence = ref.watch(presenceProvider(user.uid)).value;
    final stories = ref.watch(userStoriesProvider(user.uid));
    final seen = ref.watch(seenStoriesProvider);
    final ring = stories == null
        ? StoryRing.none
        : (isMe || stories.allSeen(seen) ? StoryRing.seen : StoryRing.unseen);
    final status = (presence?.online ?? false)
        ? 'en línea'
        : (presence?.lastSeen == null
              ? null
              : DateLabels.lastSeen(presence!.lastSeen!, DateTime.now()));

    return ResponsiveCenter(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          Center(
            child: Semantics(
              button: stories != null,
              label: stories != null ? 'Ver historias' : null,
              child: GestureDetector(
                onTap: stories == null
                    ? null
                    : () => context.push(AppRoutes.viewStories(user.uid)),
                child: UserAvatar(
                  initials: user.initials,
                  photoUrl: user.photoUrl,
                  size: 120,
                  storyRing: ring,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            user.displayName,
            style: text.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '@${user.username}',
            style: text.bodyLarge!.copyWith(color: AppColors.lime),
            textAlign: TextAlign.center,
          ),
          if (status != null && !isMe) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              status,
              style: text.bodyMedium!.copyWith(color: AppColors.greyLight),
              textAlign: TextAlign.center,
            ),
          ],
          if (user.bio.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              user.bio,
              style: text.bodyLarge!.copyWith(color: AppColors.greyLight),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          if (isMe)
            AppButton.secondary(
              label: 'Editar perfil',
              icon: Icons.edit_outlined,
              onPressed: () => context.push(AppRoutes.editProfile),
            )
          else ...[
            AppButton(
              label: 'Enviar mensaje',
              icon: Icons.chat_bubble_outline_rounded,
              isLoading: _busy,
              onPressed: _message,
            ),
            const SizedBox(height: AppSpacing.md),
            AppButton.secondary(
              label: isContact ? 'Quitar de contactos' : 'Agregar a contactos',
              icon: isContact
                  ? Icons.person_remove_outlined
                  : Icons.person_add_alt_1_rounded,
              onPressed: _busy
                  ? null
                  : () => _toggleContact(isContact: isContact),
            ),
          ],
        ],
      ),
    );
  }
}
