/// Indicador "escribiendo…" de cada chat.
///
/// Es efímero y no crítico: los errores se ignoran (un fallo solo hace que
/// el otro no vea el indicador unos segundos).
abstract interface class TypingRepository {
  /// uid → hora (del servidor) de su última marca en [chatId].
  Stream<Map<String, DateTime>> watch(String chatId);

  Future<void> setTyping(String chatId, String uid, {required bool typing});
}
