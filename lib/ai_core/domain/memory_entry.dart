enum MemoryKind { fact, preference, summary }

/// Origen de un recuerdo, para que el usuario sepa de dónde salió.
class MemorySource {
  const MemorySource({required this.chatId, this.messageIds = const []});

  final String chatId;
  final List<String> messageIds;
}

/// Recuerdo del asistente (`aiMemory/{uid}/entries/{id}`).
/// Pertenece a un único usuario y nunca se comparte.
class MemoryEntry {
  const MemoryEntry({
    required this.id,
    required this.ownerUid,
    required this.text,
    required this.kind,
    this.source,
    this.createdAt,
    this.lastUsedAt,
  });

  final String id;
  final String ownerUid;
  final String text;
  final MemoryKind kind;
  final MemorySource? source;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
}

/// Recuerdo recuperado por similitud semántica.
class ScoredMemory {
  const ScoredMemory(this.entry, this.score);

  final MemoryEntry entry;

  /// Similitud 0..1 (mayor = más relevante).
  final double score;
}
