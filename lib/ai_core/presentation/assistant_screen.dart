import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/app_routes.dart';
import '../../core/errors/result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../shared/widgets/widgets.dart';
import '../application/ai_core_providers.dart';
import '../application/assistant_controller.dart';
import '../domain/ai_gateway.dart';
import 'ai_settings_screen.dart';

/// Conversación con el asistente personal (RAG sobre tus recuerdos).
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  static const suggestions = [
    '¿Qué recuerdas de mí?',
    'Ayúdame a redactar un mensaje de disculpa',
    'Dame ideas para un plan este fin de semana',
  ];

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final value = (text ?? _input.text).trim();
    if (value.isEmpty) return;
    _input.clear();
    final result = await ref
        .read(assistantControllerProvider.notifier)
        .send(value);
    if (!mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(aiSettingsProvider);
    final state = ref.watch(assistantControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asistente'),
        actions: [
          if (state.turns.isNotEmpty)
            IconButton(
              tooltip: 'Nueva conversación',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: ref.read(assistantControllerProvider.notifier).clear,
            ),
          IconButton(
            tooltip: 'Ajustes del asistente',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => context.push(AppRoutes.aiSettings),
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: settings.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudo cargar el asistente.',
            onRetry: () => ref.invalidate(aiSettingsProvider),
          ),
          data: (s) => s.enabled
              ? Column(
                  children: [
                    Expanded(child: _conversation(state)),
                    _Composer(
                      controller: _input,
                      busy: state.busy,
                      onSend: _send,
                    ),
                  ],
                )
              : EmptyState(
                  icon: Icons.auto_awesome_rounded,
                  title: 'Tu asistente personal',
                  message:
                      'Responde preguntas, te ayuda a redactar y recuerda lo '
                      'que le permitas. Está desactivado hasta que lo actives.',
                  actionLabel: 'Activar asistente',
                  onAction: () => enableAssistantWithConsent(context, ref),
                ),
        ),
      ),
    );
  }

  Widget _conversation(AssistantState state) {
    if (state.turns.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const SizedBox(height: AppSpacing.xxl),
          const Icon(
            Icons.auto_awesome_rounded,
            size: 48,
            color: AppColors.lime,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            '¿En qué te ayudo?',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Esta conversación no se guarda.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.greyLight),
          ),
          const SizedBox(height: AppSpacing.xl),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final s in AssistantScreen.suggestions)
                ActionChip(label: Text(s), onPressed: () => _send(s)),
            ],
          ),
        ],
      );
    }
    final turns = state.turns.reversed.toList();
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: turns.length + (state.busy ? 1 : 0),
      itemBuilder: (context, i) {
        if (state.busy && i == 0) return const _Thinking();
        final turn = turns[i - (state.busy ? 1 : 0)];
        return _Bubble(turn: turn, onRetry: () => _send(turn.text));
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn, required this.onRetry});

  final AssistantTurn turn;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final mine = turn.role == AiRole.user;
    final theme = Theme.of(context);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: mine ? AppColors.lime : AppColors.greyDark,
                  borderRadius: AppRadius.lgAll,
                ),
                child: SelectableText(
                  turn.text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: mine ? AppColors.onLime : AppColors.white,
                  ),
                ),
              ),
              if (turn.failed)
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('No se envió · Reintentar'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                ),
              if (!mine && turn.memoriesUsed > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    'Usó ${turn.memoriesUsed} recuerdo'
                    '${turn.memoriesUsed == 1 ? '' : 's'}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.greyLight,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: AppSpacing.sm),
          Text('Pensando…', style: TextStyle(color: AppColors.greyLight)),
        ],
      ),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.busy,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final Future<void> Function([String?]) onSend;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              maxLength: AssistantController.maxQuestion,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Pregunta lo que quieras',
                counterText: '',
              ),
              onSubmitted: busy ? null : (_) => onSend(),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton.filled(
            tooltip: 'Enviar',
            onPressed: busy ? null : onSend,
            icon: const Icon(Icons.arrow_upward_rounded),
          ),
        ],
      ),
    ),
  );
}
