import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../media/application/image_picker_provider.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/widgets.dart';

/// Selector de imágenes inyectable (en pruebas se sustituye).
enum _PhotoAction { gallery, camera, remove }

/// Resultado de elegir foto: nueva imagen o eliminar la actual.
class AvatarChange {
  const AvatarChange.photo(File this.file) : remove = false;
  const AvatarChange.remove() : file = null, remove = true;

  final File? file;
  final bool remove;
}

/// Avatar grande con botón de cámara. Abre una hoja con las opciones.
class AvatarPicker extends ConsumerWidget {
  const AvatarPicker({
    super.key,
    required this.initials,
    required this.onChanged,
    this.photoUrl,
    this.localFile,
    this.size = 112,
    this.enabled = true,
    this.title = 'Foto de perfil',
    this.icon,
  });

  /// Título de la hoja de opciones (y etiqueta accesible).
  final String title;

  /// Icono en lugar de iniciales cuando no hay foto (grupos, canales).
  final IconData? icon;

  final String initials;
  final String? photoUrl;

  /// Foto elegida aún no subida (vista previa).
  final File? localFile;
  final ValueChanged<AvatarChange> onChanged;
  final double size;
  final bool enabled;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final hasPhoto = localFile != null || (photoUrl?.isNotEmpty ?? false);
    final action = await showActionSheet<_PhotoAction>(
      context,
      title: title,
      actions: [
        const SheetAction(
          value: _PhotoAction.gallery,
          label: 'Elegir de la galería',
          icon: Icons.photo_library_outlined,
        ),
        const SheetAction(
          value: _PhotoAction.camera,
          label: 'Tomar foto',
          icon: Icons.photo_camera_outlined,
        ),
        if (hasPhoto)
          const SheetAction(
            value: _PhotoAction.remove,
            label: 'Quitar foto',
            icon: Icons.delete_outline_rounded,
            destructive: true,
          ),
      ],
    );
    if (action == null) return;
    if (action == _PhotoAction.remove) {
      onChanged(const AvatarChange.remove());
      return;
    }
    try {
      final picked = await ref
          .read(imagePickerProvider)
          .pickImage(
            source: action == _PhotoAction.camera
                ? ImageSource.camera
                : ImageSource.gallery,
            // Reduce tamaño y peso antes de subir.
            maxWidth: 1080,
            maxHeight: 1080,
            imageQuality: 85,
            preferredCameraDevice: CameraDevice.front,
          );
      if (picked != null) onChanged(AvatarChange.photo(File(picked.path)));
    } catch (_) {
      if (context.mounted) {
        context.showSnack(
          'No se pudo acceder a la ${action == _PhotoAction.camera ? 'cámara' : 'galería'}. '
          'Revisa los permisos de la app.',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = localFile != null
        ? ClipOval(
            child: Image.file(
              localFile!,
              width: size,
              height: size,
              fit: BoxFit.cover,
            ),
          )
        : UserAvatar(
            initials: initials,
            photoUrl: photoUrl,
            size: size,
            icon: icon,
          );
    return Semantics(
      button: true,
      label: 'Cambiar ${title.toLowerCase()}',
      child: GestureDetector(
        onTap: enabled ? () => _open(context, ref) : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            avatar,
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.lime,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.black, width: 3),
                ),
                child: const Icon(
                  Icons.photo_camera_rounded,
                  size: 18,
                  color: AppColors.onLime,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
