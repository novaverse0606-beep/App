import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../profile/application/profile_providers.dart';
import '../../domain/chat.dart';
import '../../domain/message.dart';
import 'chat_identity.dart';

/// Aviso centrado de un cambio en el grupo/canal ("Ana añadió a Beto").
class SystemMessageChip extends ConsumerWidget {
  const SystemMessageChip({
    super.key,
    required this.message,
    required this.chat,
    required this.myUid,
  });

  final Message message;
  final Chat chat;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = message.system;
    final String label;
    if (event == null) {
      label = message.text ?? '';
    } else {
      String name(String uid) =>
          UserName.of(ref.watch(userProvider(uid)).value, isMe: uid == myUid);
      label = describeSystemEvent(
        event,
        message.senderId,
        name,
        channel: chat.type == ChatType.channel,
        myUid: myUid,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.sm,
      ),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: const BoxDecoration(
            color: AppColors.greyDark,
            borderRadius: AppRadius.pill,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall!
                .copyWith(color: AppColors.greyLight),
          ),
        ),
      ),
    );
  }
}
