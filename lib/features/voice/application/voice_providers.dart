import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/just_audio_engine.dart';
import '../data/record_voice_recorder.dart';
import '../domain/audio_engine.dart';
import '../domain/voice_recorder.dart';

/// Crea un grabador nuevo por cada nota de voz.
final voiceRecorderFactoryProvider = Provider<VoiceRecorder Function()>(
  (ref) => RecordVoiceRecorder.new,
);

final micPermissionProvider = Provider<MicPermission>(
  (ref) => PlatformMicPermission(),
);

final audioEngineFactoryProvider = Provider<AudioEngine Function()>(
  (ref) => JustAudioEngine.new,
);

/// Reloj inyectable (las pruebas controlan el tiempo de grabación).
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
