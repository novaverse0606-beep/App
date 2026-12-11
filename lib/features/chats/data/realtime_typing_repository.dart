import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../../core/firebase/firestore_paths.dart';
import '../domain/typing_repository.dart';

/// "Escribiendo…" en Realtime Database (`typing/{chatId}/{uid}`).
///
/// Antes vivía en el documento del chat de Firestore: cada pulsación
/// reescribía el chat, despertaba a todos los que lo escuchaban (lista de
/// chats incluida) y disparaba Functions. En RTDB es barato, y `onDisconnect`
/// borra la marca si la app se cierra o pierde la red. Solo los miembros
/// pueden leer y escribir (reglas + `chatMembers`, que mantiene la Function
/// `onChatWritten`).
class RealtimeTypingRepository implements TypingRepository {
  RealtimeTypingRepository(this._rtdb);

  final FirebaseDatabase _rtdb;

  @override
  Stream<Map<String, DateTime>> watch(String chatId) => _rtdb
      .ref(RealtimePaths.typingChat(chatId))
      .onValue
      .map((event) => parse(event.snapshot.value))
      .handleError((Object e) => debugPrint('Escribiendo: $e'));

  /// Convierte el valor del nodo (uid → milisegundos) ignorando basura.
  static Map<String, DateTime> parse(Object? value) {
    if (value is! Map) return const {};
    return {
      for (final e in value.entries)
        if (e.key is String && e.value is num)
          e.key as String: DateTime.fromMillisecondsSinceEpoch(
            (e.value as num).toInt(),
          ),
    };
  }

  @override
  Future<void> setTyping(
    String chatId,
    String uid, {
    required bool typing,
  }) async {
    final ref = _rtdb.ref(RealtimePaths.typing(chatId, uid));
    try {
      if (typing) {
        await ref.onDisconnect().remove();
        await ref.set(ServerValue.timestamp);
      } else {
        await ref.remove();
        await ref.onDisconnect().cancel();
      }
    } catch (e) {
      debugPrint('Escribiendo: $e');
    }
  }
}
