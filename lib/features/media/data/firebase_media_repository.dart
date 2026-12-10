import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../domain/media_repository.dart';

class FirebaseMediaRepository implements MediaRepository {
  FirebaseMediaRepository(this._storage, this._currentUid);

  final FirebaseStorage _storage;
  final String? Function() _currentUid;

  @override
  Future<Result<UploadedFile>> upload({
    required File file,
    required String storagePath,
    required String mimeType,
    UploadProgress? onProgress,
  }) => guard(() async {
    final ref = _storage.ref(storagePath);
    final task = ref.putFile(
      file,
      SettableMetadata(
        contentType: mimeType,
        cacheControl: 'private, max-age=31536000',
        // Las reglas de Storage exigen que coincida con el usuario.
        customMetadata: {'uploaderUid': _currentUid() ?? ''},
      ),
    );
    final sub = onProgress == null
        ? null
        : task.snapshotEvents.listen((s) {
            if (s.totalBytes > 0) {
              onProgress(s.bytesTransferred / s.totalBytes);
            }
          });
    try {
      final snap = await task;
      return UploadedFile(
        url: await ref.getDownloadURL(),
        storagePath: storagePath,
        mimeType: mimeType,
        sizeBytes: snap.totalBytes,
      );
    } finally {
      await sub?.cancel();
    }
  }, mapError: mapFirebaseError);

  @override
  Future<Result<UploadedFile>> copy({
    required String fromPath,
    required String toPath,
    required String mimeType,
  }) => guard(() async {
    final bytes = await _storage.ref(fromPath).getData(AppLimits.fileMaxBytes);
    if (bytes == null) throw const NotFoundFailure();
    final ref = _storage.ref(toPath);
    final snap = await ref.putData(
      bytes,
      SettableMetadata(
        contentType: mimeType,
        cacheControl: 'private, max-age=31536000',
        customMetadata: {'uploaderUid': _currentUid() ?? ''},
      ),
    );
    return UploadedFile(
      url: await ref.getDownloadURL(),
      storagePath: toPath,
      mimeType: mimeType,
      sizeBytes: snap.totalBytes,
    );
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> delete(String storagePath) => guard(() async {
    try {
      await _storage.ref(storagePath).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  }, mapError: mapFirebaseError);
}
