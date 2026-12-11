import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/message.dart';

enum MessageAction {
  reply,
  copy,
  forward,
  star,
  unstar,
  pin,
  unpin,
  edit,
  transcribe,
  delete,
}

/// Lo que eligió el usuario en el menú: una reacción o una acción.
typedef MessageMenuChoice = ({String? emoji, MessageAction? action});

const quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Hoja con reacciones rápidas y acciones disponibles para [message].
Future<MessageMenuChoice?> showMessageMenu(
  BuildContext context, {
  required Message message,
  required String myUid,
  required bool starred,
  required bool pinned,
  required bool canPin,
  required bool canPost,
  bool canTranscribe = false,
}) {
  final text = message.text;
  final actions = <(MessageAction, String, IconData, bool)>[
    if (canPost) (MessageAction.reply, 'Responder', Icons.reply_rounded, false),
    if (text != null && text.isNotEmpty)
      (MessageAction.copy, 'Copiar', Icons.copy_rounded, false),
    (MessageAction.forward, 'Reenviar', Icons.shortcut_rounded, false),
    starred
        ? (MessageAction.unstar, 'Quitar destacado', Icons.star_rounded, false)
        : (MessageAction.star, 'Destacar', Icons.star_outline_rounded, false),
    if (canPin)
      pinned
          ? (MessageAction.unpin, 'Desfijar', Icons.push_pin_outlined, false)
          : (MessageAction.pin, 'Fijar', Icons.push_pin_rounded, false),
    if (message.canEdit(myUid))
      (MessageAction.edit, 'Editar', Icons.edit_outlined, false),
    if (canTranscribe &&
        message.type == MessageType.voice &&
        message.transcript?.status != TranscriptStatus.done)
      (
        MessageAction.transcribe,
        'Transcribir',
        Icons.subtitles_outlined,
        false,
      ),
    (MessageAction.delete, 'Eliminar', Icons.delete_outline_rounded, true),
  ];
  final mine = message.reactions[myUid];

  return showModalBottomSheet<MessageMenuChoice>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canPost)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final emoji in quickReactions)
                      Semantics(
                        button: true,
                        selected: emoji == mine,
                        label: 'Reaccionar con $emoji',
                        excludeSemantics: true,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () =>
                              Navigator.of(context)
                                  .pop((emoji: emoji, action: null)),
                          child: Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: emoji == mine
                                  ? AppColors.limeSoft
                                  : AppColors.greyDark,
                              border: emoji == mine
                                  ? Border.all(color: AppColors.lime)
                                  : null,
                            ),
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 24),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const Divider(height: 1),
            for (final (action, label, icon, destructive) in actions)
              ListTile(
                leading: Icon(
                  icon,
                  color: destructive ? AppColors.danger : AppColors.white,
                ),
                title: Text(
                  label,
                  style: destructive
                      ? const TextStyle(color: AppColors.danger)
                      : null,
                ),
                onTap: () =>
                    Navigator.of(context).pop((emoji: null, action: action)),
              ),
          ],
        ),
      ),
    ),
  );
}

enum DeleteScope { forMe, forEveryone }

/// Pregunta cómo eliminar. "Para todos" solo si el usuario puede.
Future<DeleteScope?> showDeleteDialog(
  BuildContext context, {
  required bool canDeleteForEveryone,
}) => showDialog<DeleteScope>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('¿Eliminar mensaje?'),
    content: Text(
      canDeleteForEveryone
          ? 'Puedes eliminarlo solo para ti o para todos los participantes.'
          : 'Se eliminará solo para ti.',
    ),
    actionsOverflowDirection: VerticalDirection.up,
    actionsOverflowButtonSpacing: AppSpacing.xs,
    actions: [
      TextButton(
        style: TextButton.styleFrom(foregroundColor: AppColors.greyLight),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: AppColors.danger),
        onPressed: () => Navigator.of(context).pop(DeleteScope.forMe),
        child: const Text('Eliminar para mí'),
      ),
      if (canDeleteForEveryone)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: () => Navigator.of(context).pop(DeleteScope.forEveryone),
          child: const Text('Eliminar para todos'),
        ),
    ],
  ),
);
