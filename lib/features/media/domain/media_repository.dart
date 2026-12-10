import 'dart:io';

import '../../../core/errors/result.dart';

/// Progreso de subida: 0..1.
typedef UploadProgress = void Function(double progress);

class UploadedFile {
  const UploadedFile({
    required this.url,
    required this.storagePath,
    required this.mimeType,
    required this.sizeBytes,
  });

  final String url;
  final String storagePath;
  final String mimeType;
  final int sizeBytes;
}

abstract interface class MediaRepository {
  Future<Result<UploadedFile>> upload({
    required File file,
    required String storagePath,
    required String mimeType,
    UploadProgress? onProgress,
  });

  Future<Result<void>> delete(String storagePath);
}
