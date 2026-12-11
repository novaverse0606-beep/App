import '../../../core/firebase/firestore_converters.dart';
import '../domain/story.dart';

abstract final class StoryMapper {
  static Story fromFirestore(String id, Map<String, Object?> data) => Story(
    id: id,
    authorId: FirestoreRead.string(data['authorId']),
    type: FirestoreRead.enumByName(
      StoryType.values,
      data['type'],
      StoryType.text,
    ),
    mediaUrl: FirestoreRead.stringOrNull(data['mediaUrl']),
    mediaPath: FirestoreRead.stringOrNull(data['mediaPath']),
    text: FirestoreRead.stringOrNull(data['text']),
    backgroundColor: FirestoreRead.integer(data['background']),
    audience: FirestoreRead.enumByName(
      StoryAudience.values,
      data['audience'],
      StoryAudience.contacts,
    ),
    createdAt: FirestoreRead.date(data['createdAt']),
    // Sin fecha de expiración se considera expirada (nunca se muestra).
    expiresAt:
        FirestoreRead.date(data['expiresAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );

  static StoryView viewFromFirestore(String viewerId, Map<String, Object?> d) =>
      StoryView(
        viewerId: viewerId,
        viewedAt: FirestoreRead.date(d['viewedAt']),
        reaction: FirestoreRead.stringOrNull(d['reaction']),
      );
}
