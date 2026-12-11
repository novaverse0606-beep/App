import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/widgets.dart';
import '../application/ai_core_providers.dart';

/// Interruptor "El asistente aprende de este chat". Solo aparece si el
/// usuario activó el asistente y el aprendizaje.
class AiChatPermissionTile extends ConsumerWidget {
  const AiChatPermissionTile({super.key, required this.chatId});

  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(aiSettingsProvider).value;
    if (settings == null || !settings.enabled || !settings.learningEnabled) {
      return const SizedBox.shrink();
    }
    final authorized = settings.authorizedChatIds.contains(chatId);
    return SwitchListTile(
      secondary: const Icon(Icons.auto_awesome_outlined),
      title: const Text('El asistente aprende de este chat'),
      subtitle: Text(
        settings.includeOthersMessages
            ? 'De tus mensajes y los de los demás'
            : 'Solo de tus mensajes',
      ),
      value: authorized,
      onChanged: (on) async {
        if (!on) {
          final ok = await showConfirmDialog(
            context,
            title: 'Revocar permiso',
            message:
                'Se borrarán los recuerdos que salieron de este chat y el '
                'asistente dejará de aprender de él.',
            confirmLabel: 'Revocar',
            destructive: true,
          );
          if (!ok) return;
        }
        final result = await ref
            .read(aiSettingsControllerProvider.notifier)
            .setChatAuthorized(settings, chatId, authorized: on);
        if (!context.mounted) return;
        result.fold((_) {}, context.showFailure);
      },
    );
  }
}
