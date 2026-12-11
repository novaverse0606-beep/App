import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../domain/ai_gateway.dart';
import 'ai_core_providers.dart';

class AssistantTurn {
  const AssistantTurn({
    required this.role,
    required this.text,
    this.memoriesUsed = 0,
    this.failed = false,
  });

  final AiRole role;
  final String text;

  /// Recuerdos usados como contexto para esta respuesta.
  final int memoriesUsed;

  /// La pregunta no obtuvo respuesta (se puede reintentar).
  final bool failed;
}

class AssistantState {
  const AssistantState({this.turns = const [], this.busy = false});

  final List<AssistantTurn> turns;
  final bool busy;
}

/// Conversación con el asistente. No se guarda en ningún sitio: vive
/// mientras la pantalla está abierta.
class AssistantController extends Notifier<AssistantState> {
  static const maxQuestion = 2000;
  static const historyTurns = 12;

  @override
  AssistantState build() => const AssistantState();

  Future<Result<void>> send(String raw) async {
    final question = raw.trim();
    if (question.isEmpty || state.busy) return const Result.ok(null);
    if (question.length > maxQuestion) {
      return const Result.err(
        ValidationFailure('La pregunta es demasiado larga.'),
      );
    }
    final history = [
      for (final t in state.turns)
        if (!t.failed)
          t.role == AiRole.user
              ? AiMessage.user(t.text)
              : AiMessage.assistant(t.text),
    ];
    final start = history.length > historyTurns
        ? history.length - historyTurns
        : 0;
    state = AssistantState(
      turns: [
        ...state.turns,
        AssistantTurn(role: AiRole.user, text: question),
      ],
      busy: true,
    );
    final result = await ref
        .read(aiGatewayProvider)
        .ask(question, history: history.sublist(start));
    if (!ref.mounted) return const Result.ok(null);
    switch (result) {
      case Ok(:final value):
        state = AssistantState(
          turns: [
            ...state.turns,
            AssistantTurn(
              role: AiRole.assistant,
              text: value.answer,
              memoriesUsed: value.memoryIds.length,
            ),
          ],
        );
        return const Result.ok(null);
      case Err(:final failure):
        final turns = [...state.turns];
        turns[turns.length - 1] = AssistantTurn(
          role: AiRole.user,
          text: question,
          failed: true,
        );
        state = AssistantState(turns: turns);
        return Result.err(failure);
    }
  }

  void clear() => state = const AssistantState();
}

final assistantControllerProvider =
    NotifierProvider.autoDispose<AssistantController, AssistantState>(
      AssistantController.new,
    );
