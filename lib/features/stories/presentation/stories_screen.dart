import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_labels.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../media/application/image_picker_provider.dart';
import '../../profile/application/profile_providers.dart';
import '../application/story_providers.dart';
import '../domain/story.dart';

enum _NewStory { text, gallery, camera }

/// Abre la hoja para crear una historia (texto, galería o cámara).
Future<void> startNewStory(BuildContext context, WidgetRef ref) async {
  final choice = await showActionSheet<_NewStory>(
    context,
    title: 'Nueva historia',
    actions: const [
      SheetAction(
        value: _NewStory.text,
        label: 'Texto',
        icon: Icons.text_fields_rounded,
      ),
      SheetAction(
        value: _NewStory.gallery,
        label: 'Foto de la galería',
        icon: Icons.photo_library_outlined,
      ),
      SheetAction(
        value: _NewStory.camera,
        label: 'Tomar foto',
        icon: Icons.photo_camera_outlined,
      ),
    ],
  );
  if (choice == null || !context.mounted) return;
  if (choice == _NewStory.text) {
    unawaited(context.push(AppRoutes.newTextStory));
    return;
  }
  try {
    final picked = await ref
        .read(imagePickerProvider)
        .pickImage(
          source: choice == _NewStory.camera
              ? ImageSource.camera
              : ImageSource.gallery,
          maxWidth: 1440,
          maxHeight: 2560,
          imageQuality: 85,
        );
    if (picked == null || !context.mounted) return;
    unawaited(context.push(AppRoutes.newImageStory, extra: File(picked.path)));
  } catch (_) {
    if (context.mounted) {
      context.showSnack(
        'No se pudo acceder a la '
        '${choice == _NewStory.camera ? 'cámara' : 'galería'}. '
        'Revisa los permisos de la app.',
        isError: true,
      );
    }
  }
}

/// Pestaña "Historias": la propia arriba, luego las de contactos
/// (sin ver primero). Duran 24 horas.
class StoriesScreen extends ConsumerWidget {
  const StoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(storyFeedProvider);
    final publishing = ref.watch(storyControllerProvider);
    final seen = ref.watch(seenStoriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historias'),
        actions: [
          IconButton(
            tooltip: 'Nueva historia',
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: publishing != null
                ? null
                : () => startNewStory(context, ref),
          ),
        ],
        bottom: publishing == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  value: publishing == 0 ? null : publishing,
                ),
              ),
      ),
      body: ResponsiveCenter(
        child: feed.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudieron cargar las historias.',
            onRetry: () => ref
              ..invalidate(feedStoriesProvider)
              ..invalidate(ownStoriesProvider),
          ),
          data: (data) {
            final unseen = [
              for (final g in data.others)
                if (!g.allSeen(seen)) g,
            ];
            final viewed = [
              for (final g in data.others)
                if (g.allSeen(seen)) g,
            ];
            return ListView(
              children: [
                _MyStoryTile(mine: data.mine, publishing: publishing != null),
                if (data.others.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.xxl),
                    child: EmptyState(
                      icon: Icons.amp_stories_outlined,
                      title: 'No hay historias',
                      message:
                          'Las historias de tus contactos duran 24 horas y '
                          'aparecerán aquí.',
                    ),
                  ),
                if (unseen.isNotEmpty) ...[
                  const SectionHeader('Recientes'),
                  for (final g in unseen) _AuthorTile(group: g, seen: false),
                ],
                if (viewed.isNotEmpty) ...[
                  const SectionHeader('Vistas'),
                  for (final g in viewed) _AuthorTile(group: g, seen: true),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MyStoryTile extends ConsumerWidget {
  const _MyStoryTile({required this.mine, required this.publishing});

  final AuthorStories? mine;
  final bool publishing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    final text = Theme.of(context).textTheme;
    final mine = this.mine;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          UserAvatar(
            initials: me?.initials ?? '',
            photoUrl: me?.photoUrl,
            size: 56,
            storyRing: mine == null ? StoryRing.none : StoryRing.seen,
          ),
          if (mine == null)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: AppColors.lime,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.black, width: 2),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 16,
                  color: AppColors.onLime,
                ),
              ),
            ),
        ],
      ),
      title: Text('Mi historia', style: text.titleMedium),
      subtitle: Text(
        publishing
            ? 'Publicando…'
            : mine == null
            ? 'Toca para añadir una historia'
            : '${mine.stories.length} '
                  '${mine.stories.length == 1 ? 'historia' : 'historias'} · '
                  '${DateLabels.ago(mine.latest.publishedAt, DateTime.now())}',
        style: text.bodyMedium!.copyWith(color: AppColors.greyLight),
      ),
      trailing: mine == null
          ? null
          : IconButton(
              tooltip: 'Añadir otra historia',
              icon: const Icon(Icons.add_circle_outline_rounded),
              onPressed: publishing ? null : () => startNewStory(context, ref),
            ),
      onTap: publishing || me == null
          ? null
          : mine == null
          ? () => startNewStory(context, ref)
          : () => context.push(AppRoutes.viewStories(me.uid)),
    );
  }
}

class _AuthorTile extends ConsumerWidget {
  const _AuthorTile({required this.group, required this.seen});

  final AuthorStories group;
  final bool seen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider(group.authorId)).value;
    final text = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      leading: UserAvatar(
        initials: user?.initials ?? '',
        photoUrl: user?.photoUrl,
        size: 56,
        storyRing: seen ? StoryRing.seen : StoryRing.unseen,
      ),
      title: Text(
        user?.displayName ?? '…',
        style: text.titleMedium,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        DateLabels.ago(group.latest.publishedAt, DateTime.now()),
        style: text.bodyMedium!.copyWith(color: AppColors.greyLight),
      ),
      onTap: () => context.push(AppRoutes.viewStories(group.authorId)),
    );
  }
}
