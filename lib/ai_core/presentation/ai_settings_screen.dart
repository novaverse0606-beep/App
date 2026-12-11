import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/app_routes.dart';
import '../../core/errors/result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../features/auth/application/session.dart';
import '../../features/chats/application/chat_providers.dart';
import '../../features/chats/domain/chat.dart';
import '../../features/chats/presentation/widgets/chat_identity.dart';
import '../../shared/widgets/widgets.dart';
import '../application/ai_core_providers.dart';
import '../domain/ai_settings.dart';

/// Texto de consentimiento (se muestra al activar el asistente).
const aiConsentText =
    'El asistente usa servicios de IA en la nube: Claude (Anthropic) para '
    'responder y extraer recuerdos, y Google Cloud para buscarlos y '
    'transcribir notas de voz. Solo se envía lo necesario para cada '
    'petición.\n\n'
    '• Solo aprende de los chats que autorices, y por defecto solo de tus '
    'propios mensajes.\n'
    '• Tus mensajes no se usan para entrenar ningún modelo: se guardan '
    'como recuerdos privados que solo tú ves.\n'
    '• Puedes ver, borrar cada recuerdo o borrarlos todos cuando quieras.';

/// Ajustes → Asistente IA: consentimiento, aprendizaje, chats autorizados,
/// transcripción y acceso a los recuerdos.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  bool _learning = false;

  Future<void> _save(AiSettings next) async {
    final result = await ref
        .read(aiSettingsControllerProvider.notifier)
        .save(next);
    if (!mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  Future<void> _toggleEnabled(AiSettings s, bool on) async {
    if (on) {
      final ok = await showConfirmDialog(
        context,
        title: 'Activar el asistente',
        message: aiConsentText,
        confirmLabel: 'Acepto y activar',
      );
      if (!ok) return;
    }
    await _save(s.copyWith(enabled: on));
  }

  Future<void> _toggleOthers(AiSettings s, bool on) async {
    if (on) {
      final ok = await showConfirmDialog(
        context,
        title: 'Incluir mensajes de los demás',
        message:
            'El asistente también aprenderá de lo que otras personas te '
            'escriben en los chats autorizados. Ellas no lo sabrán: actívalo '
            'solo si te parece apropiado.',
        confirmLabel: 'Incluir',
      );
      if (!ok) return;
    }
    await _save(s.copyWith(includeOthersMessages: on));
  }

  Future<void> _toggleChat(AiSettings s, Chat chat, bool on) async {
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
        .setChatAuthorized(s, chat.id, authorized: on);
    if (!mounted) return;
    result.fold(
      (_) => context.showSnack(
        on ? 'El asistente aprenderá de este chat' : 'Permiso revocado',
      ),
      context.showFailure,
    );
  }

  Future<void> _learnNow(AiSettings s) async {
    setState(() => _learning = true);
    final gateway = ref.read(aiGatewayProvider);
    var added = 0;
    String? error;
    for (final id in s.authorizedChatIds) {
      final r = await gateway.learn(id);
      switch (r) {
        case Ok(:final value):
          added += value.added;
        case Err(:final failure):
          error ??= failure.message;
      }
    }
    if (!mounted) return;
    setState(() => _learning = false);
    context.showSnack(
      error ??
          (added == 0
              ? 'No hay nada nuevo que recordar'
              : 'Se añadieron $added recuerdo${added == 1 ? '' : 's'}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(aiSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Asistente IA')),
      body: ResponsiveCenter(
        child: settings.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudieron cargar los ajustes de IA.',
            onRetry: () => ref.invalidate(aiSettingsProvider),
          ),
          data: _body,
        ),
      ),
    );
  }

  Widget _body(AiSettings s) {
    final busy = ref.watch(aiSettingsControllerProvider);
    final memories = ref.watch(memoriesProvider).value?.length;
    final on = s.enabled;
    final learning = on && s.learningEnabled;
    return ListView(
      children: [
        const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: _PrivacyCard(),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.auto_awesome_rounded),
          title: const Text('Activar asistente'),
          subtitle: Text(on ? 'Activado' : 'Desactivado: no se procesa nada'),
          value: on,
          onChanged: busy ? null : (v) => _toggleEnabled(s, v),
        ),
        const SectionHeader('Aprendizaje'),
        SwitchListTile(
          secondary: const Icon(Icons.psychology_outlined),
          title: const Text('Aprender de mis chats'),
          subtitle: const Text('Solo de los chats que autorices abajo'),
          value: s.learningEnabled,
          onChanged: on && !busy
              ? (v) => _save(s.copyWith(learningEnabled: v))
              : null,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.forum_outlined),
          title: const Text('Incluir mensajes de los demás'),
          subtitle: const Text('Por defecto solo se usan los tuyos'),
          value: s.includeOthersMessages,
          onChanged: learning && !busy ? (v) => _toggleOthers(s, v) : null,
        ),
        const SectionHeader('Chats autorizados'),
        ..._chatTiles(s, enabled: learning && !busy),
        const SectionHeader('Transcripción'),
        SwitchListTile(
          secondary: const Icon(Icons.subtitles_outlined),
          title: const Text('Transcribir notas de voz'),
          subtitle: const Text('Opción "Transcribir" en cada nota de voz'),
          value: s.transcriptionEnabled,
          onChanged: on && !busy
              ? (v) => _save(s.copyWith(transcriptionEnabled: v))
              : null,
        ),
        const SectionHeader('Memoria'),
        ListTile(
          leading: const Icon(Icons.bookmarks_outlined),
          title: const Text('Recuerdos'),
          subtitle: Text(
            memories == null
                ? 'Lo que el asistente sabe de ti'
                : '$memories recuerdo${memories == 1 ? '' : 's'}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push(AppRoutes.aiMemories),
        ),
        ListTile(
          leading: _learning
              ? const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded),
          title: const Text('Aprender ahora'),
          subtitle: const Text('Revisa los mensajes nuevos de tus chats'),
          enabled: learning && s.authorizedChatIds.isNotEmpty && !_learning,
          onTap: () => _learnNow(s),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }

  List<Widget> _chatTiles(AiSettings s, {required bool enabled}) {
    final chats = ref.watch(chatsProvider).value ?? const <Chat>[];
    final uid = ref.watch(currentUidProvider);
    // Los canales son públicos o de otros: no se ofrecen.
    final eligible = [
      for (final c in chats)
        if (c.type != ChatType.channel && c.isMember(uid)) c,
    ];
    if (eligible.isEmpty) {
      return const [
        ListTile(
          leading: Icon(Icons.chat_bubble_outline_rounded),
          title: Text('Aún no tienes chats'),
        ),
      ];
    }
    return [
      for (final chat in eligible)
        Builder(
          builder: (context) {
            final identity = ChatIdentity.resolve(ref, chat, uid);
            return SwitchListTile(
              secondary: UserAvatar(
                initials: identity.initials,
                photoUrl: identity.photoUrl,
                icon: identity.icon,
                size: 36,
              ),
              title: Text(identity.title),
              value: s.authorizedChatIds.contains(chat.id),
              onChanged: enabled ? (v) => _toggleChat(s, chat, v) : null,
            );
          },
        ),
    ];
  }
}

class _PrivacyCard extends StatelessWidget {
  const _PrivacyCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.blackSecondary,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: AppColors.greyMid),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, color: AppColors.lime),
              const SizedBox(width: AppSpacing.sm),
              Text('Tu privacidad', style: theme.textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            aiConsentText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.greyLight,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

/// Activa el asistente tras mostrar el consentimiento. `true` si se activó.
Future<bool> enableAssistantWithConsent(
  BuildContext context,
  WidgetRef ref,
) async {
  final ok = await showConfirmDialog(
    context,
    title: 'Activar el asistente',
    message: aiConsentText,
    confirmLabel: 'Acepto y activar',
  );
  if (!ok || !context.mounted) return false;
  final current = ref.read(aiSettingsProvider).value ?? AiSettings.disabled;
  final result = await ref
      .read(aiSettingsControllerProvider.notifier)
      .save(current.copyWith(enabled: true));
  if (!context.mounted) return false;
  if (result case Err(:final failure)) {
    context.showFailure(failure);
    return false;
  }
  return true;
}
