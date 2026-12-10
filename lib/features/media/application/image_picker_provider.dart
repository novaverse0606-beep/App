import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Selector de imágenes nativo (sobrescribible en pruebas).
final imagePickerProvider = Provider<ImagePicker>((ref) => ImagePicker());
