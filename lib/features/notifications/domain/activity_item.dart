import '../../../core/errors/result.dart';

enum ActivityType { reaction, storyReply, groupAdded, contactAdded, unknown }

/// Elemento de la pestaña Actividad (`notifications/{uid}/items/{id}`).
/// Solo lo crean las Cloud Functions.
class ActivityItem {
  const ActivityItem({
    required this.id,
    required this.type,
    required this.actorId,
    required this.read,
    this.chatId,
    this.messageId,
    this.storyId,
    this.emoji,
    this.preview,
    this.title,
    this.createdAt,
  });

  static const pageSize = 100;

  final String id;
  final ActivityType type;
  final String actorId;
  final String? chatId;
  final String? messageId;
  final String? storyId;
  final String? emoji;
  final String? preview;

  /// Nombre del grupo (en `groupAdded`).
  final String? title;
  final bool read;
  final DateTime? createdAt;
}

abstract interface class ActivityRepository {
  /// Los [ActivityItem.pageSize] más recientes.
  Stream<List<ActivityItem>> watch(String uid);

  Future<Result<void>> markRead(String uid, Iterable<String> ids);

  Future<Result<void>> delete(String uid, String id);
}
