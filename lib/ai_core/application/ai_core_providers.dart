import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/result.dart';
import '../../core/firebase/firebase_providers.dart';
import '../../features/auth/application/session.dart';
import '../../features/chats/application/chat_providers.dart';
import '../../features/chats/domain/chat.dart';
import '../data/callable_ai_gateway.dart';
import '../data/firestore_ai_settings_repository.dart';
import '../data/firestore_memory_repository.dart';
import '../domain/ai_events.dart';
import '../domain/ai_gateway.dart';
import '../domain/ai_repositories.dart';
import '../domain/ai_settings.dart';
import '../domain/memory_entry.dart';

final aiSettingsRepositoryProvider = Provider<AiSettingsRepository>(
  (ref) => FirestoreAiSettingsRepository(ref.watch(firestoreProvider)),
);

final memoryRepositoryProvider = Provider<MemoryRepository>(
  (ref) => FirestoreMemoryRepository(ref.watch(firestoreProvider)),
);

final aiGatewayProvider = Provider<AiGateway>(
  (ref) => CallableAiGateway(ref.watch(cloudFunctionsProvider)),
);

final aiSettingsProvider = StreamProvider<AiSettings>(
  (ref) => ref
      .watch(aiSettingsRepositoryProvider)
      .watch(ref.watch(currentUidProvider)),
);

final memoriesProvider = StreamProvider<List<MemoryEntry>>(
  (ref) => ref
      .watch(memoryRepositoryProvider)
      .watchAll(ref.watch(currentUidProvider)),
);

/// Cambios de consentimiento. Revocar un chat borra sus recuerdos;
/// apagar el asistente no borra nada (el usuario decide en "Recuerdos").
class AiSettingsController extends Notifier<bool> {
  @override
  bool build() => false;

  String get _uid => ref.read(currentUidProvider);

  Future<Result<void>> save(AiSettings next) async {
    state = true;
    try {
      return await ref.read(aiSettingsRepositoryProvider).save(_uid, next);
    } finally {
      if (ref.mounted) state = false;
    }
  }

  /// Autoriza o revoca [chatId] para el aprendizaje.
  Future<Result<void>> setChatAuthorized(
    AiSettings current,
    String chatId, {
    required bool authorized,
  }) async {
    final ids = {...current.authorizedChatIds};
    authorized ? ids.add(chatId) : ids.remove(chatId);
    final saved = await save(current.copyWith(authorizedChatIds: ids));
    if (saved is Err<void>) return saved;
    if (!authorized) {
      return ref.read(memoryRepositoryProvider).deleteFromChat(_uid, chatId);
    }
    // Primera pasada sobre los mensajes recientes del chat.
    if (current.enabled && current.learningEnabled) {
      unawaited(ref.read(aiGatewayProvider).learn(chatId));
    }
    return const Result.ok(null);
  }
}

final aiSettingsControllerProvider =
    NotifierProvider<AiSettingsController, bool>(AiSettingsController.new);

/// Programa el aprendizaje: cuenta los mensajes propios que llegan a los
/// chats autorizados y, cada [batchSize], pide al servidor que aprenda de
/// ellos (el servidor vuelve a aplicar la política completa).
class LearningScheduler implements AiEventSink {
  LearningScheduler(this._learn);

  static const batchSize = 15;

  final Future<Object?> Function(String chatId) _learn;
  final _pending = <String, int>{};
  final _running = <String>{};

  @override
  void add(AiEvent event) {
    if (event is! MessageObserved) return;
    final chatId = event.chat.id;
    final count = (_pending[chatId] ?? 0) + 1;
    _pending[chatId] = count;
    if (count >= batchSize && !_running.contains(chatId)) {
      _pending[chatId] = 0;
      _running.add(chatId);
      unawaited(_learn(chatId).whenComplete(() => _running.remove(chatId)));
    }
  }
}

final aiEventSinkProvider = Provider<AiEventSink>(
  (ref) =>
      LearningScheduler((chatId) => ref.read(aiGatewayProvider).learn(chatId)),
);

/// Observa la lista de chats y avisa a AI_CORE de cada mensaje propio
/// nuevo en un chat autorizado, solo si el usuario activó el aprendizaje.
final aiLearningObserverProvider = Provider<void>((ref) {
  final uid = ref.watch(
    sessionProvider.select((s) => s is SessionReady ? s.user.uid : null),
  );
  if (uid == null) return;
  final settings = ref.watch(aiSettingsProvider).value ?? AiSettings.disabled;
  if (!settings.enabled || !settings.learningEnabled) return;
  final sink = ref.read(aiEventSinkProvider);
  final seen = <String, String>{};
  var primed = false;
  ref.listen(chatsProvider, (_, next) {
    final chats = next.value;
    if (chats == null) return;
    for (final Chat chat in chats) {
      final last = chat.lastMessage;
      if (last == null) continue;
      final previous = seen[chat.id];
      seen[chat.id] = last.id;
      // La primera lista solo marca el punto de partida.
      if (!primed || previous == last.id) continue;
      if (last.senderId != uid && !settings.includeOthersMessages) continue;
      if (!settings.authorizedChatIds.contains(chat.id)) continue;
      sink.add(MessageObserved(uid, chat: chat, lastMessage: last));
    }
    primed = true;
  }, fireImmediately: true);
  debugPrint(
    'AI_CORE: aprendizaje activo en ${settings.authorizedChatIds.length} chats',
  );
});
