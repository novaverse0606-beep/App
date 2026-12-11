import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../chats/application/attachment_picker.dart';
import '../../media/domain/media_repository.dart';
import '../domain/story.dart';
import '../domain/story_repository.dart';
import 'story_mapper.dart';

class FirestoreStoryRepository implements StoryRepository {
  FirestoreStoryRepository(this._db, this._media, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final FirebaseFirestore _db;
  final MediaRepository _media;
  final DateTime Function() _clock;

  CollectionReference<Map<String, Object?>> get _stories =>
      _db.collection(FirestorePaths.stories);

  Stream<List<Story>> _watch(Query<Map<String, Object?>> query, DateTime now) =>
      query
          .where('expiresAt', isGreaterThan: Timestamp.fromDate(now))
          .orderBy('expiresAt')
          .limit(500)
          .snapshots()
          .map(
            (snap) => [
              for (final d in snap.docs)
                StoryMapper.fromFirestore(d.id, d.data()),
            ],
          );

  @override
  Stream<List<Story>> watchFeed(String uid, DateTime now) =>
      _watch(_stories.where('viewerIds', arrayContains: uid), now);

  @override
  Stream<List<Story>> watchOwn(String uid, DateTime now) =>
      _watch(_stories.where('authorId', isEqualTo: uid), now);

  @override
  Stream<List<Story>> watchPublicBy(String authorId, DateTime now) => _watch(
    _stories
        .where('authorId', isEqualTo: authorId)
        .where('audience', isEqualTo: StoryAudience.everyone.name),
    now,
  );

  @override
  Future<Result<String>> publish(
    String uid,
    StoryDraft draft, {
    required List<String> viewerIds,
    void Function(double progress)? onProgress,
  }) => guard(() async {
    final doc = _stories.doc();
    final data = <String, Object?>{
      'authorId': uid,
      'audience': draft.audience.name,
      // Sin el propio autor: sus historias se leen con `watchOwn`.
      'viewerIds': [
        for (final v in viewerIds.toSet())
          if (v != uid) v,
      ].take(2000).toList(),
      'createdAt': writeDate(null),
      'expiresAt': Timestamp.fromDate(_clock().add(Story.lifetime)),
    };
    switch (draft) {
      case TextStoryDraft(:final text, :final backgroundColor):
        final trimmed = text.trim();
        if (trimmed.isEmpty) {
          throw const ValidationFailure('Escribe algo para tu historia.');
        }
        if (trimmed.length > Story.maxTextLength) {
          throw const ValidationFailure('El texto es demasiado largo.');
        }
        data.addAll({
          'type': StoryType.text.name,
          'text': trimmed,
          'background': backgroundColor,
        });
      case ImageStoryDraft(:final image, :final caption):
        final name = image.path.split(RegExp(r'[/\\]')).last;
        final ext = name.contains('.') ? name.split('.').last : 'jpg';
        final uploaded = await _media.upload(
          file: image,
          storagePath: StoragePaths.story(uid, '${doc.id}.$ext'),
          mimeType: mimeTypeFor(name, fallback: 'image/jpeg'),
          onProgress: onProgress,
        );
        final UploadedFile file;
        switch (uploaded) {
          case Ok(:final value):
            file = value;
          case Err(:final failure):
            throw failure;
        }
        final text = caption?.trim();
        data.addAll({
          'type': StoryType.image.name,
          'mediaUrl': file.url,
          'mediaPath': file.storagePath,
          if (text != null && text.isNotEmpty)
            'text': text.length > Story.maxTextLength
                ? text.substring(0, Story.maxTextLength)
                : text,
        });
    }
    await doc.set(data);
    return doc.id;
  }, mapError: mapFirebaseError);

  DocumentReference<Map<String, Object?>> _view(String storyId, String uid) =>
      _db.collection(FirestorePaths.storyViewers(storyId)).doc(uid);

  @override
  Future<Result<bool>> hasViewed(String storyId, String viewerUid) => guard(
    () async => (await _view(storyId, viewerUid).get()).exists,
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<void>> markViewed(String storyId, String viewerUid) => guard(
    () => _view(
      storyId,
      viewerUid,
    ).set({'viewedAt': writeDate(null)}, SetOptions(merge: true)),
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<void>> react(String storyId, String viewerUid, String emoji) =>
      guard(
        () => _view(storyId, viewerUid).set({
          'viewedAt': writeDate(null),
          'reaction': emoji,
        }, SetOptions(merge: true)),
        mapError: mapFirebaseError,
      );

  @override
  Stream<List<StoryView>> watchViewers(String storyId) => _db
      .collection(FirestorePaths.storyViewers(storyId))
      .orderBy('viewedAt', descending: true)
      .limit(500)
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            StoryMapper.viewFromFirestore(d.id, d.data()),
        ],
      );

  @override
  Future<Result<void>> delete(Story story) => guard(() async {
    await _stories.doc(story.id).delete();
    final path = story.mediaPath;
    // Si falla (p. ej. sin conexión), lo borra `onStoryDeleted`.
    if (path != null) await _media.delete(path);
  }, mapError: mapFirebaseError);
}
