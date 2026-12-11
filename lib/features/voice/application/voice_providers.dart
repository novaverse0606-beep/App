import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/just_audio_engine.dart';
import '../data/record_voice_recorder.dart';
import '../domain/audio_engine.dart';
import '../domain/voice_recorder.dart';

export '../../../core/utils/clock.dart' show clockProvider;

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
