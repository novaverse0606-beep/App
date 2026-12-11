import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../application/chat_providers.dart';
import 'chat_list_view.dart';

/// Pestaña "Chats": conversaciones en tiempo real.
class ChatsScreen extends ConsumerStatefulWidget {
  const ChatsScreen({super.key});

  @override
  ConsumerState<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends ConsumerState<ChatsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(chatListProvider);
    final uid = ref.watch(currentUidProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chats'),
        actions: [
          IconButton(
            tooltip: 'Asistente',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => context.push(AppRoutes.assistant),
          ),
          IconButton(
            tooltip: 'Mensajes destacados',
            icon: const Icon(Icons.star_outline_rounded),
            onPressed: () => context.push(AppRoutes.starredMessages),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nuevo chat',
        onPressed: () => context.push(AppRoutes.newChat),
        child: const Icon(Icons.edit_square),
      ),
      body: ResponsiveCenter(
        child: list.when(
          loading: () => ListView(
            children: List.generate(8, (_) => const SkeletonListTile()),
          ),
          error: (e, _) => ErrorState(
            message: 'No se pudieron cargar tus chats.',
            onRetry: () {
              ref
                ..invalidate(chatsProvider)
                ..invalidate(chatSettingsProvider);
            },
          ),
          data: (data) {
            if (data.active.isEmpty && data.archived.isEmpty) {
              return EmptyState(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'Aún no hay conversaciones',
                message:
                    'Busca a alguien por su nombre o @usuario y escríbele.',
                actionLabel: 'Nuevo chat',
                onAction: () => context.push(AppRoutes.newChat),
              );
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  child: AppSearchField(
                    hint: 'Buscar chats',
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                Expanded(
                  child: ChatListView(
                    entries: data.active,
                    query: _query,
                    header: data.archived.isEmpty
                        ? null
                        : _ArchivedRow(
                            count: data.archived.length,
                            unread: data.archivedUnread(uid),
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ArchivedRow extends StatelessWidget {
  const _ArchivedRow({required this.count, required this.unread});

  final int count;
  final int unread;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      leading: const SizedBox(
        width: 52,
        child: Icon(Icons.archive_outlined, color: AppColors.greyLight),
      ),
      title: Text('Archivados', style: text.titleMedium),
      trailing: unread > 0
          ? CountBadge(count: unread, muted: true)
          : Text(
              '$count',
              style: text.labelMedium!.copyWith(color: AppColors.greyLight),
            ),
      onTap: () => context.push(AppRoutes.archivedChats),
    );
  }
}

/// Chats archivados.
class ArchivedChatsScreen extends ConsumerWidget {
  const ArchivedChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(chatListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Archivados')),
      body: ResponsiveCenter(
        child: list.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudieron cargar tus chats.',
            onRetry: () => ref.invalidate(chatsProvider),
          ),
          data: (data) => data.archived.isEmpty
              ? const EmptyState(
                  icon: Icons.archive_outlined,
                  title: 'No hay chats archivados',
                  message:
                      'Mantén pulsado un chat y elige «Archivar» para '
                      'ocultarlo de la lista principal.',
                )
              : ChatListView(entries: data.archived),
        ),
      ),
    );
  }
}
