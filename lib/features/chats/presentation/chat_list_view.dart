import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/search_keys.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../application/chat_providers.dart';
import 'widgets/chat_identity.dart';
import 'widgets/chat_tile.dart';

enum _ChatAction { pin, unpin, mute, unmute, archive, unarchive, markRead }

/// Lista de chats (activos o archivados) con filtro local por nombre.
class ChatListView extends ConsumerWidget {
  const ChatListView({
    super.key,
    required this.entries,
    this.query = '',
    this.header,
  });

  final List<ChatEntry> entries;
  final String query;

  /// Fila adicional al principio (p. ej. "Archivados").
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);
    final q = SearchKeys.normalize(query);
    final visible = q.isEmpty
        ? entries
        : [
            for (final e in entries)
              if (SearchKeys.normalize(
                ChatIdentity.resolve(ref, e.chat, uid).title,
              ).contains(q))
                e,
          ];
    if (visible.isEmpty && q.isNotEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'Sin resultados',
        message: 'Ningún chat coincide con «$query».',
      );
    }
    final hasHeader = header != null && q.isEmpty;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: visible.length + (hasHeader ? 1 : 0),
      itemBuilder: (context, index) {
        if (hasHeader && index == 0) return header!;
        final entry = visible[index - (hasHeader ? 1 : 0)];
        return ChatTile(
          key: ValueKey(entry.chat.id),
          entry: entry,
          myUid: uid,
          onTap: () => context.push(AppRoutes.chat(entry.chat.id)),
          onLongPress: () => _showOptions(context, ref, entry, uid),
        );
      },
    );
  }

  Future<void> _showOptions(
    BuildContext context,
    WidgetRef ref,
    ChatEntry entry,
    String uid,
  ) async {
    final s = entry.settings;
    final muted = s.isMutedAt(DateTime.now());
    final action = await showActionSheet<_ChatAction>(
      context,
      title: ChatIdentity.resolve(ref, entry.chat, uid).title,
      actions: [
        if (entry.chat.unreadFor(uid) > 0)
          const SheetAction(
            value: _ChatAction.markRead,
            label: 'Marcar como leído',
            icon: Icons.mark_chat_read_outlined,
          ),
        if (!s.archived)
          s.pinned
              ? const SheetAction(
                  value: _ChatAction.unpin,
                  label: 'Desfijar',
                  icon: Icons.push_pin_outlined,
                )
              : const SheetAction(
                  value: _ChatAction.pin,
                  label: 'Fijar arriba',
                  icon: Icons.push_pin_rounded,
                ),
        muted
            ? const SheetAction(
                value: _ChatAction.unmute,
                label: 'Activar notificaciones',
                icon: Icons.notifications_active_outlined,
              )
            : const SheetAction(
                value: _ChatAction.mute,
                label: 'Silenciar',
                icon: Icons.notifications_off_outlined,
              ),
        s.archived
            ? const SheetAction(
                value: _ChatAction.unarchive,
                label: 'Desarchivar',
                icon: Icons.unarchive_outlined,
              )
            : const SheetAction(
                value: _ChatAction.archive,
                label: 'Archivar',
                icon: Icons.archive_outlined,
              ),
      ],
    );
    if (action == null || !context.mounted) return;
    final repo = ref.read(chatRepositoryProvider);
    if (action == _ChatAction.markRead) {
      final result = await repo.markRead(entry.chat.id, uid);
      if (result case Err(:final failure) when context.mounted) {
        context.showFailure(failure);
      }
      return;
    }
    final next = switch (action) {
      _ChatAction.pin => s.copyWith(pinned: true, pinnedAt: DateTime.now()),
      _ChatAction.unpin => s.copyWith(pinned: false),
      _ChatAction.mute => s.copyWith(muted: true, clearMutedUntil: true),
      _ChatAction.unmute => s.copyWith(muted: false, clearMutedUntil: true),
      // Al archivar se desfija, como en la mayoría de mensajeros.
      _ChatAction.archive => s.copyWith(archived: true, pinned: false),
      _ChatAction.unarchive => s.copyWith(archived: false),
      _ChatAction.markRead => s,
    };
    final result = await repo.updateChatSettings(uid, entry.chat.id, next);
    if (!context.mounted) return;
    switch (result) {
      case Err(:final failure):
        context.showFailure(failure);
      case Ok():
        if (action == _ChatAction.archive) {
          context.showSnack('Chat archivado');
        }
    }
  }
}
