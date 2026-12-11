import 'package:cloud_functions/cloud_functions.dart' hide Result;

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/firebase/firebase_error_mapper.dart';
import '../domain/ai_gateway.dart';

/// [AiGateway] con las Cloud Functions de `functions/src/ai/core.ts`.
class CallableAiGateway implements AiGateway {
  CallableAiGateway(this._functions);

  final FirebaseFunctions _functions;

  static AppFailure mapError(Object e) {
    if (e is FirebaseFunctionsException) {
      final message = e.message;
      return switch (e.code) {
        'unavailable' ||
        'deadline-exceeded' when message == null => NetworkFailure(cause: e),
        'failed-precondition' ||
        'resource-exhausted' ||
        'invalid-argument' ||
        'unavailable' when message != null => ValidationFailure(message),
        'permission-denied' => PermissionFailure(
          message ?? 'No tienes permiso para realizar esta acción.',
          e,
        ),
        'not-found' => NotFoundFailure(message ?? 'No se encontró.'),
        _ => UnexpectedFailure(cause: e),
      };
    }
    return mapFirebaseError(e);
  }

  Future<Map<Object?, Object?>> _call(
    String name,
    Map<String, Object?> data, {
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final result = await _functions
        .httpsCallable(name, options: HttpsCallableOptions(timeout: timeout))
        .call<Object?>(data);
    final value = result.data;
    return value is Map ? value : const {};
  }

  @override
  Future<Result<AssistantReply>> ask(
    String question, {
    List<AiMessage> history = const [],
  }) => guard(() async {
    final data = await _call('aiAsk', {
      'question': question,
      'history': [
        for (final m in history) {'role': m.role.name, 'content': m.content},
      ],
    });
    final ids = data['memoryIds'];
    return AssistantReply(
      answer: '${data['answer'] ?? ''}',
      memoryIds: ids is List ? [for (final i in ids) '$i'] : const [],
    );
  }, mapError: mapError);

  @override
  Future<Result<void>> remember(String text) =>
      guard(() => _call('aiRemember', {'text': text}), mapError: mapError);

  @override
  Future<Result<LearnResult>> learn(String chatId) => guard(() async {
    final data = await _call('aiLearn', {'chatId': chatId});
    int n(Object? v) => v is num ? v.toInt() : 0;
    return LearnResult(
      added: n(data['added']),
      processed: n(data['processed']),
    );
  }, mapError: mapError);

  @override
  Future<Result<String>> transcribe({
    required String chatId,
    required String messageId,
  }) => guard(() async {
    final data = await _call('transcribeVoice', {
      'chatId': chatId,
      'messageId': messageId,
    }, timeout: const Duration(minutes: 9));
    return '${data['text'] ?? ''}';
  }, mapError: mapError);
}
