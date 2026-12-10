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
import '../application/chat_providers.dart';
import '../domain/message_repository.dart';
import 'widgets/chat_identity.dart';

/// Mensajes destacados del usuario. Se recarga cuando cambia la lista de ids.
final starredMessagesProvider =
    FutureProvider.autoDispose<List<StarredMessage>>((ref) async {
      final uid = ref.watch(currentUidProvider);
      // Recalcula al destacar o quitar un mensaje.
      await ref.watch(starredIdsProvider.future);
      final result = await ref
          .read(messageRepositoryProvider)
          .starredMessages(uid);
      return switch (result) {
        Ok(:final value) => value,
        Err(:final failure) => throw failure,
      };
    });

class StarredMessagesScreen extends ConsumerWidget {
  const StarredMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);
    final async = ref.watch(starredMessagesProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Destacados')),
      body: ResponsiveCenter(
        child: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudieron cargar tus mensajes destacados.',
            onRetry: () => ref.invalidate(starredMessagesProvider),
          ),
          data: (items) => items.isEmpty
              ? const EmptyState(
                  icon: Icons.star_outline_rounded,
                  title: 'Nada destacado todavía',
                  message:
                      'Mantén pulsado un mensaje y elige «Destacar» para '
                      'encontrarlo rápido aquí.',
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final m = items[i].message;
                    final at = m.createdAt;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xs,
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: UserName(
                              m.senderId,
                              myUid: uid,
                              style: text.labelLarge!.copyWith(
                                color: AppColors.lime,
                              ),
                            ),
                          ),
                          if (at != null)
                            Text(
                              DateLabels.chatListTime(at, DateTime.now()),
                              style: text.labelSmall!.copyWith(
                                color: AppColors.greyLight,
                              ),
                            ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          m.text?.isNotEmpty ?? false ? m.text! : m.preview,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Quitar destacado',
                        icon: const Icon(
                          Icons.star_rounded,
                          color: AppColors.lime,
                        ),
                        onPressed: () async {
                          final result = await ref
                              .read(messageRepositoryProvider)
                              .setStarred(uid, m, starred: false);
                          if (result case Err(:final failure)
                              when context.mounted) {
                            context.showFailure(failure);
                          }
                        },
                      ),
                      onTap: () => context.push(AppRoutes.chat(m.chatId)),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
