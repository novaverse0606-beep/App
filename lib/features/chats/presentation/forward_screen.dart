import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../application/chat_providers.dart';
import 'widgets/chat_identity.dart';

/// Elegir uno o varios chats a los que reenviar. Devuelve sus ids.
class ForwardScreen extends ConsumerStatefulWidget {
  const ForwardScreen({super.key, required this.excludeChatId});

  /// El chat de origen no se ofrece como destino.
  final String excludeChatId;

  static const maxTargets = 5;

  @override
  ConsumerState<ForwardScreen> createState() => _ForwardScreenState();
}

class _ForwardScreenState extends ConsumerState<ForwardScreen> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final list = ref.watch(chatListProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selected.isEmpty
              ? 'Reenviar a…'
              : '${_selected.length} seleccionado${_selected.length == 1 ? '' : 's'}',
        ),
      ),
      floatingActionButton: _selected.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: 'Reenviar',
              onPressed: () => Navigator.of(context).pop(_selected.toList()),
              child: const Icon(Icons.send_rounded),
            ),
      body: list.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorState(
          message: 'No se pudieron cargar tus chats.',
          onRetry: () => ref.invalidate(chatsProvider),
        ),
        data: (data) {
          final targets = [
            for (final e in [...data.active, ...data.archived])
              if (e.chat.id != widget.excludeChatId && e.chat.canPost(uid))
                e.chat,
          ];
          if (targets.isEmpty) {
            return const EmptyState(
              icon: Icons.forum_outlined,
              title: 'No hay otros chats',
              message: 'Empieza una conversación para poder reenviar.',
            );
          }
          return ListView.builder(
            itemCount: targets.length,
            itemBuilder: (context, i) {
              final chat = targets[i];
              final identity = ChatIdentity.resolve(ref, chat, uid);
              final selected = _selected.contains(chat.id);
              return CheckboxListTile(
                value: selected,
                activeColor: AppColors.lime,
                checkColor: AppColors.onLime,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                ),
                secondary: ChatAvatar(identity: identity, size: 44),
                title: Text(identity.title),
                onChanged: (v) {
                  if (v == true &&
                      _selected.length >= ForwardScreen.maxTargets) {
                    context.showSnack(
                      'Puedes reenviar a ${ForwardScreen.maxTargets} chats '
                      'como máximo.',
                      isError: true,
                    );
                    return;
                  }
                  setState(() {
                    v == true
                        ? _selected.add(chat.id)
                        : _selected.remove(chat.id);
                  });
                },
              );
            },
          );
        },
      ),
    );
  }
}
