import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../media/application/image_picker_provider.dart';

/// Archivo elegido por el usuario para adjuntar.
class PickedAttachment {
  const PickedAttachment({
    required this.file,
    required this.name,
    required this.sizeBytes,
    required this.mimeType,
  });

  final File file;
  final String name;
  final int sizeBytes;
  final String mimeType;

  bool get isImage => mimeType.startsWith('image/');
}

/// Abstrae los selectores nativos para poder probar la UI.
abstract interface class AttachmentPicker {
  Future<PickedAttachment?> pickImage({required bool fromCamera});

  Future<PickedAttachment?> pickDocument();
}

class NativeAttachmentPicker implements AttachmentPicker {
  NativeAttachmentPicker(this._images);

  final ImagePicker _images;

  @override
  Future<PickedAttachment?> pickImage({required bool fromCamera}) async {
    final x = await _images.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      // Reduce el peso sin perder calidad visible en pantallas de móvil.
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 85,
    );
    if (x == null) return null;
    final file = File(x.path);
    return PickedAttachment(
      file: file,
      name: x.name,
      sizeBytes: await file.length(),
      mimeType: mimeTypeFor(x.name, fallback: 'image/jpeg'),
    );
  }

  @override
  Future<PickedAttachment?> pickDocument() async {
    final picked = await FilePicker.pickFile();
    final path = picked?.path;
    if (picked == null || path == null) return null;
    final file = File(path);
    return PickedAttachment(
      file: file,
      name: picked.name,
      sizeBytes: picked.lengthSync() ?? await file.length(),
      mimeType: mimeTypeFor(picked.name),
    );
  }
}

final attachmentPickerProvider = Provider<AttachmentPicker>(
  (ref) => NativeAttachmentPicker(ref.watch(imagePickerProvider)),
);

const _mimeTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'heif': 'image/heif',
  'pdf': 'application/pdf',
  'txt': 'text/plain',
  'csv': 'text/csv',
  'json': 'application/json',
  'zip': 'application/zip',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'mp3': 'audio/mpeg',
  'm4a': 'audio/mp4',
  'aac': 'audio/aac',
  'ogg': 'audio/ogg',
  'wav': 'audio/wav',
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
};

/// Tipo MIME por extensión (los selectores nativos no siempre lo dan).
String mimeTypeFor(
  String fileName, {
  String fallback = 'application/octet-stream',
}) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return fallback;
  return _mimeTypes[fileName.substring(dot + 1).toLowerCase()] ?? fallback;
}
