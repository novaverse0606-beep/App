import '../../core/errors/result.dart';
import 'ai_settings.dart';
import 'memory_entry.dart';

abstract interface class AiSettingsRepository {
  Stream<AiSettings> watch(String uid);

  Future<Result<void>> save(String uid, AiSettings settings);
}

/// Memoria por usuario. Toda operación recibe el `uid` dueño; las reglas de
/// seguridad impiden acceder a la memoria de otra persona.
abstract interface class MemoryRepository {
  Stream<List<MemoryEntry>> watchAll(String uid);

  Future<Result<MemoryEntry>> add(
    String uid, {
    required String text,
    required MemoryKind kind,
    required List<double> embedding,
    MemorySource? source,
  });

  Future<Result<List<ScoredMemory>>> searchSimilar(
    String uid,
    List<double> queryEmbedding, {
    int limit = 8,
  });

  Future<Result<void>> delete(String uid, String entryId);

  Future<Result<void>> deleteAll(String uid);

  /// Borra los recuerdos que provienen de un chat (al revocar su permiso).
  Future<Result<void>> deleteFromChat(String uid, String chatId);
}
