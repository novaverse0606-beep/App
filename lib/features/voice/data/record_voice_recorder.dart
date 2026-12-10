import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../domain/voice_recorder.dart';

/// Graba AAC-LC mono a 48 kbps: ~360 KB por minuto, voz nítida y muy por
/// debajo del límite de 10 MB de Storage incluso en 15 minutos.
class RecordVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  static const config = RecordConfig(
    encoder: AudioEncoder.aacLc,
    bitRate: 48000,
    sampleRate: 44100,
    numChannels: 1,
    autoGain: true,
    echoCancel: true,
    noiseSuppress: true,
  );

  @override
  Future<void> start() async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(config, path: path);
  }

  @override
  Stream<double> levels() => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 80))
      .map((a) => a.current);

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<void> dispose() => _recorder.dispose();
}

class PlatformMicPermission implements MicPermission {
  @override
  Future<MicAccess> request() async {
    final status = await Permission.microphone.request();
    if (status.isGranted || status.isLimited) return MicAccess.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return MicAccess.permanentlyDenied;
    }
    return MicAccess.denied;
  }

  @override
  Future<void> openSettings() => openAppSettings();
}

/// Borra un archivo temporal sin fallar si ya no existe.
Future<void> deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException {
    // Es temporal: el sistema lo limpiará.
  }
}
