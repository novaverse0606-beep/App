import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../domain/audio_engine.dart';

class JustAudioEngine implements AudioEngine {
  final _player = AudioPlayer();

  @override
  Future<Duration?> load(String url) => _player.setUrl(url);

  @override
  Future<void> play() async {
    // `play()` de just_audio termina cuando se pausa o acaba: no se espera.
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Stream<Duration> get positions => _player.positionStream;

  @override
  Stream<EngineState> get states => _player.playerStateStream.map(
    (s) => EngineState(
      playing: s.playing && s.processingState != ProcessingState.completed,
      completed: s.processingState == ProcessingState.completed,
    ),
  );

  @override
  Future<void> dispose() => _player.dispose();
}
