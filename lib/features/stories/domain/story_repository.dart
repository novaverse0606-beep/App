import 'dart:io';

import '../../../core/errors/result.dart';
import 'story.dart';

abstract interface class StoryRepository {
  /// Historias activas de los autores indicados (contactos + propio).
  Stream<List<Story>> watchActiveStories(List<String> authorIds);

  Future<Result<void>> publishImage(
    String uid,
    File image, {
    String? caption,
    StoryAudience audience = StoryAudience.contacts,
  });

  Future<Result<void>> publishText(
    String uid,
    String text, {
    required int backgroundColor,
    StoryAudience audience = StoryAudience.contacts,
  });

  Future<Result<void>> markViewed(String storyId, String viewerUid);

  Future<Result<void>> react(String storyId, String viewerUid, String emoji);

  Stream<List<StoryView>> watchViewers(String storyId);

  Future<Result<void>> delete(Story story);
}
