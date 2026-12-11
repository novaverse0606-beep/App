import '../../core/errors/result.dart';
import 'ai_settings.dart';
import 'memory_entry.dart';

abstract interface class AiSettingsRepository {
  Stream<AiSettings> watch(String uid);

  Future<Result<void>> save(String uid, AiSettings settings);
}

/// Memoria por usuario. Los recuerdos los crean las Cloud Functions (que
/// calculan los embeddings); el dueño los ve y los borra. Las reglas de
/// seguridad impiden acceder a la memoria de otra persona.
abstract interface class MemoryRepository {
  static const maxEntries = 1000;

  Stream<List<MemoryEntry>> watchAll(String uid);

  Future<Result<void>> delete(String uid, String entryId);

  Future<Result<void>> deleteAll(String uid);

  /// Borra los recuerdos que provienen de un chat (al revocar su permiso).
  Future<Result<void>> deleteFromChat(String uid, String chatId);
}
