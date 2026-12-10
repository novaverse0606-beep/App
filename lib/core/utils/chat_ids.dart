/// Id determinista para chats directos: el mismo par de usuarios siempre
/// produce el mismo id, sin necesidad de consultar si ya existe.
String directChatId(String uidA, String uidB) {
  if (uidA == uidB) {
    throw ArgumentError('Un chat directo requiere dos usuarios distintos.');
  }
  final sorted = [uidA, uidB]..sort();
  return 'direct_${sorted[0]}_${sorted[1]}';
}
