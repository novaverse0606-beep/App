import 'dart:io';

/// Nota de voz terminada, lista para subir.
class RecordedVoice {
  const RecordedVoice({
    required this.file,
    required this.duration,
    required this.waveform,
    this.mimeType = 'audio/mp4',
  });

  final File file;
  final Duration duration;

  /// Barras normalizadas 0..1 (ver `Waveform.downsample`).
  final List<double> waveform;
  final String mimeType;
}

/// Grabador de audio del micrófono (abstracto para poder probarlo).
abstract interface class VoiceRecorder {
  /// Empieza a grabar en un archivo temporal.
  Future<void> start();

  /// Nivel de entrada en dBFS mientras se graba.
  Stream<double> levels();

  Future<void> pause();

  Future<void> resume();

  /// Termina y devuelve la ruta del archivo (o `null` si falló).
  Future<String?> stop();

  /// Termina y borra lo grabado.
  Future<void> cancel();

  Future<void> dispose();
}

enum MicAccess { granted, denied, permanentlyDenied }

/// Permiso de micrófono.
abstract interface class MicPermission {
  Future<MicAccess> request();

  /// Abre los ajustes de la app (cuando el permiso se denegó para siempre).
  Future<void> openSettings();
}
