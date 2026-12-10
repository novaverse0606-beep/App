/// Punto de extensión para cifrado de extremo a extremo (E2EE).
///
/// ESTADO ACTUAL: **no hay E2EE**. [PlaintextCipher] guarda el contenido tal
/// cual (`enc: "none"`). Los datos viajan por TLS y Google los cifra en
/// reposo, pero el backend puede leerlos.
///
/// Para implementar E2EE (p. ej. protocolo Signal / MLS para grupos):
/// 1. Publicar claves públicas por dispositivo en `users/{uid}/devices`.
/// 2. Implementar esta interfaz con un esquema nuevo (`enc: "x3dh-v1"`).
/// 3. Mover búsqueda de mensajes y AI_CORE a procesamiento en el dispositivo,
///    porque el servidor ya no podrá leer el texto.
abstract interface class MessageCipher {
  /// Identificador guardado en el campo `enc` del mensaje.
  String get scheme;

  Future<String> encrypt(String plaintext, {required String chatId});

  Future<String> decrypt(String payload, {required String chatId});
}

class PlaintextCipher implements MessageCipher {
  const PlaintextCipher();

  @override
  String get scheme => 'none';

  @override
  Future<String> encrypt(String plaintext, {required String chatId}) async =>
      plaintext;

  @override
  Future<String> decrypt(String payload, {required String chatId}) async =>
      payload;
}
