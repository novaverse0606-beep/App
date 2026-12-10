import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/session.dart';
import '../domain/chat.dart';
import 'chat_providers.dart';

/// `true` si el último mensaje de [chat] es de otro y aún no se marcó
/// como entregado a [uid].
bool needsDeliveryMark(Chat chat, String uid) {
  final last = chat.lastMessage;
  final at = chat.lastMessageAt;
  if (last == null || at == null || last.senderId == uid) return false;
  final state = chat.memberState[uid];
  final delivered = state?.deliveredAt;
  final read = state?.readAt;
  bool reached(DateTime? mark) => mark != null && !mark.isBefore(at);
  return !reached(delivered) && !reached(read);
}

/// Mientras la app está abierta, marca como "entregado" cada mensaje nuevo
/// que llega a la lista de chats (doble check gris para el remitente).
/// Con la app cerrada lo hará la notificación push (Etapa 7).
final deliveryReceiptsProvider = Provider<void>((ref) {
  final uid = ref.watch(
    sessionProvider.select((s) => s is SessionReady ? s.user.uid : null),
  );
  if (uid == null) return;
  final repo = ref.read(chatRepositoryProvider);
  // chatId → id del último mensaje ya marcado (evita repetir escrituras
  // mientras el `serverTimestamp` está pendiente).
  final marked = <String, String>{};
  ref.listen(chatsProvider, (_, next) {
    for (final chat in next.value ?? const <Chat>[]) {
      final lastId = chat.lastMessage?.id;
      if (lastId == null || marked[chat.id] == lastId) continue;
      if (!needsDeliveryMark(chat, uid)) continue;
      marked[chat.id] = lastId;
      unawaited(repo.markDelivered(chat.id, uid));
    }
  }, fireImmediately: true);
});
