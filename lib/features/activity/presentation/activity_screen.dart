import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/date_labels.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../notifications/application/notification_providers.dart';
import '../../notifications/domain/activity_item.dart';
import '../../profile/application/profile_providers.dart';

/// Pestaña "Actividad": reacciones a tus mensajes, respuestas a tus
/// historias, grupos a los que te añadieron y quién te agregó.
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  Future<void> _markAllRead(
    BuildContext context,
    WidgetRef ref,
    List<ActivityItem> items,
  ) async {
    final ids = [
      for (final i in items)
        if (!i.read) i.id,
    ];
    final result = await ref
        .read(activityRepositoryProvider)
        .markRead(ref.read(currentUidProvider), ids);
    if (!context.mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(activityProvider);
    final unread = ref.watch(unreadActivityCountProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Actividad'),
        actions: [
          if (unread > 0)
            IconButton(
              tooltip: 'Marcar todo como leído',
              icon: const Icon(Icons.done_all_rounded),
              onPressed: () =>
                  _markAllRead(context, ref, activity.value ?? const []),
            ),
        ],
      ),
      body: ResponsiveCenter(
        child: activity.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudo cargar tu actividad.',
            onRetry: () => ref.invalidate(activityProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'Todo al día',
                message:
                    'Reacciones, respuestas a tus historias y grupos nuevos '
                    'aparecerán aquí.',
              );
            }
            final fresh = [
              for (final i in items)
                if (!i.read) i,
            ];
            final old = [
              for (final i in items)
                if (i.read) i,
            ];
            return ListView(
              children: [
                if (fresh.isNotEmpty) ...[
                  const SectionHeader('Nuevas'),
                  for (final i in fresh)
                    ActivityTile(key: ValueKey(i.id), item: i),
                ],
                if (old.isNotEmpty) ...[
                  const SectionHeader('Anteriores'),
                  for (final i in old)
                    ActivityTile(key: ValueKey(i.id), item: i),
                ],
                const SizedBox(height: AppSpacing.xxl),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Texto de un elemento de actividad (sin el nombre de quien lo hizo).
String describeActivity(ActivityItem item) => switch (item.type) {
  ActivityType.reaction =>
    'reaccionó ${item.emoji ?? ''} a tu mensaje'.replaceAll('  ', ' '),
  ActivityType.storyReply => 'respondió a tu historia',
  ActivityType.groupAdded =>
    item.title == null || item.title!.isEmpty
        ? 'te añadió a un grupo'
        : 'te añadió a «${item.title}»',
  ActivityType.contactAdded => 'te agregó a sus contactos',
  ActivityType.unknown => '',
};

/// Pantalla que abre un elemento de actividad.
String? activityRoute(ActivityItem item) => switch (item.type) {
  ActivityType.contactAdded => AppRoutes.user(item.actorId),
  _ when item.chatId != null => AppRoutes.chat(item.chatId!),
  _ => null,
};

class ActivityTile extends ConsumerWidget {
  const ActivityTile({super.key, required this.item});

  final ActivityItem item;

  IconData get _icon => switch (item.type) {
    ActivityType.reaction => Icons.favorite_rounded,
    ActivityType.storyReply => Icons.reply_rounded,
    ActivityType.groupAdded => Icons.group_add_rounded,
    ActivityType.contactAdded => Icons.person_add_alt_1_rounded,
    ActivityType.unknown => Icons.notifications_rounded,
  };

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final uid = ref.read(currentUidProvider);
    final repo = ref.read(activityRepositoryProvider);
    if (!item.read) unawaited(repo.markRead(uid, [item.id]));
    final route = activityRoute(item);
    if (route != null) await context.push(route);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final result = await ref
        .read(activityRepositoryProvider)
        .delete(ref.read(currentUidProvider), item.id);
    if (!context.mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actor = ref.watch(userProvider(item.actorId)).value;
    final name = actor?.displayName ?? 'Alguien';
    final now = ref.watch(clockProvider)();
    final at = item.createdAt;
    final preview = item.preview;
    final theme = Theme.of(context);

    return Dismissible(
      key: ValueKey('dismiss-${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        color: AppColors.danger,
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.white),
      ),
      onDismissed: (_) => _delete(context, ref),
      child: ListTile(
        onTap: () => _open(context, ref),
        leading: SizedBox.square(
          dimension: 48,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              UserAvatar(
                initials: actor?.initials ?? '?',
                photoUrl: actor?.photoUrl,
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.black, width: 2),
                  ),
                  child: Icon(_icon, size: 12, color: AppColors.onLime),
                ),
              ),
            ],
          ),
        ),
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              TextSpan(text: ' ${describeActivity(item)}'),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: preview == null || preview.isEmpty
            ? null
            : Text(
                preview,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.greyLight,
                ),
              ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (at != null)
              Text(
                DateLabels.ago(at, now),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.greyLight,
                ),
              ),
            if (!item.read) ...[
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                label: 'sin leer',
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
