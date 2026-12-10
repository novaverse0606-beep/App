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

  /// Copia un archivo existente a otra ruta (p. ej. al reenviar un adjunto
  /// a otro chat, cuyas reglas exigen que el archivo viva en su carpeta).
  Future<Result<UploadedFile>> copy({
    required String fromPath,
    required String toPath,
    required String mimeType,
  });

  Future<Result<void>> delete(String storagePath);
}
