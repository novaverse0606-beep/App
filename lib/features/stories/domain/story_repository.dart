import '../../../core/errors/result.dart';
import 'story.dart';

abstract interface class StoryRepository {
  /// Historias de otros que incluyen a [uid] en su audiencia.
  Stream<List<Story>> watchFeed(String uid, DateTime now);

  /// Historias propias activas.
  Stream<List<Story>> watchOwn(String uid, DateTime now);

  /// Historias públicas (audiencia "todos") de [authorId].
  Stream<List<Story>> watchPublicBy(String authorId, DateTime now);

  /// Sube la imagen (si la hay) y crea la historia. [viewerIds] son los
  /// contactos del autor en este momento.
  Future<Result<String>> publish(
    String uid,
    StoryDraft draft, {
    required List<String> viewerIds,
    void Function(double progress)? onProgress,
  });

  Future<Result<bool>> hasViewed(String storyId, String viewerUid);

  Future<Result<void>> markViewed(String storyId, String viewerUid);

  Future<Result<void>> react(String storyId, String viewerUid, String emoji);

  Stream<List<StoryView>> watchViewers(String storyId);

  /// Borra la historia y su archivo. La Function `onStoryDeleted` limpia
  /// además las visualizaciones.
  Future<Result<void>> delete(Story story);
}
