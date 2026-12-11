import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/date_labels.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../profile/application/profile_providers.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat.dart';
import '../../domain/delivery_status.dart';
import '../../domain/message.dart';
import 'chat_identity.dart';
import 'delivery_ticks.dart';
import 'typing_builder.dart';

/// Fila de la lista de chats.
class ChatTile extends ConsumerWidget {
  const ChatTile({
    super.key,
    required this.entry,
    required this.myUid,
    required this.onTap,
    required this.onLongPress,
  });

  final ChatEntry entry;
  final String myUid;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = entry.chat;
    final settings = entry.settings;
    final identity = ChatIdentity.resolve(ref, chat, myUid);
    final text = Theme.of(context).textTheme;
    final unread = chat.unreadFor(myUid);
    final now = DateTime.now();
    final muted = settings.isMutedAt(now);
    final at = chat.lastMessageAt;

    return Semantics(
      button: true,
      label: [
        identity.title,
        if (unread > 0) '$unread sin leer',
        if (settings.pinned) 'fijado',
        if (muted) 'silenciado',
      ].join(', '),
      excludeSemantics: true,
      onLongPressHint: 'Opciones del chat',
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              ChatAvatar(identity: identity),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            identity.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium,
                          ),
                        ),
                        if (at != null)
                          Text(
                            DateLabels.chatListTime(at, now),
                            style: text.labelSmall!.copyWith(
                              color: unread > 0 && !muted
                                  ? AppColors.lime
                                  : AppColors.greyLight,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: TypingBuilder(
                            chat: chat,
                            myUid: myUid,
                            builder: (context, typing) => typing.isNotEmpty
                                ? Text(
                                    'escribiendo…',
                                    style: text.bodyMedium!.copyWith(
                                      color: AppColors.lime,
                                    ),
                                  )
                                : _LastMessageLine(chat: chat, myUid: myUid),
                          ),
                        ),
                        if (muted)
                          const Padding(
                            padding: EdgeInsets.only(left: AppSpacing.xs),
                            child: Icon(
                              Icons.notifications_off_outlined,
                              size: 16,
                              color: AppColors.greyFaint,
                            ),
                          ),
                        if (settings.pinned)
                          const Padding(
                            padding: EdgeInsets.only(left: AppSpacing.xs),
                            child: Icon(
                              Icons.push_pin_rounded,
                              size: 16,
                              color: AppColors.greyLight,
                            ),
                          ),
                        if (unread > 0)
                          Padding(
                            padding: const EdgeInsets.only(left: AppSpacing.sm),
                            child: CountBadge(count: unread, muted: muted),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LastMessageLine extends ConsumerWidget {
  const _LastMessageLine({required this.chat, required this.myUid});

  final Chat chat;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = chat.lastMessage;
    final style = Theme.of(context).textTheme.bodyMedium!
        .copyWith(color: AppColors.greyLight);
    if (last == null) {
      return Text('Sin mensajes', style: style);
    }
    if (last.type == MessageType.system) {
      final event = last.system;
      return Text(
        event == null
            ? last.preview
            : describeSystemEvent(
                event,
                last.senderId,
                (uid) => UserName.of(
                  ref.watch(userProvider(uid)).value,
                  isMe: uid == myUid,
                ),
                channel: chat.type == ChatType.channel,
                myUid: myUid,
              ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final mine = last.senderId == myUid;
    final status = mine ? _statusOf(last) : null;
    // En grupos se antepone el nombre de quien escribió.
    final prefix = mine
        ? 'Tú: '
        : (chat.type == ChatType.group
              ? '${UserName.of(ref.watch(userProvider(last.senderId)).value).split(' ').first}: '
              : '');
    return Row(
      children: [
        if (status != null) ...[
          DeliveryTicks(status: status),
          const SizedBox(width: AppSpacing.xs),
        ],
        Expanded(
          child: Text(
            '$prefix${last.preview}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }

  /// Estado del último mensaje propio (mismo cálculo que en la conversación).
  DeliveryStatus _statusOf(LastMessage last) => deliveryStatusOf(
    Message(
      id: last.id,
      chatId: chat.id,
      senderId: last.senderId,
      type: last.type,
      createdAt: last.createdAt ?? chat.lastMessageAt,
      isPending: last.createdAt == null && chat.lastMessageAt == null,
    ),
    chat,
  );
}
