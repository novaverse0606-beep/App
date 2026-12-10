import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../chats/domain/message.dart';
import '../domain/audio_engine.dart';
import 'voice_providers.dart';

/// Estado de la nota de voz que suena (solo una a la vez en toda la app).
class VoicePlayback {
  const VoicePlayback({
    this.messageId,
    this.playing = false,
    this.loading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1,
  });

  final String? messageId;
  final bool playing;
  final bool loading;
  final Duration position;
  final Duration duration;

  /// Se mantiene entre notas, como en los mensajeros habituales.
  final double speed;

  bool isCurrent(String id) => messageId == id;

  double get progress => duration.inMilliseconds <= 0
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);

  VoicePlayback copyWith({
    String? messageId,
    bool? playing,
    bool? loading,
    Duration? position,
    Duration? duration,
    double? speed,
  }) => VoicePlayback(
    messageId: messageId ?? this.messageId,
    playing: playing ?? this.playing,
    loading: loading ?? this.loading,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    speed: speed ?? this.speed,
  );
}

class VoicePlaybackController extends Notifier<VoicePlayback> {
  static const speeds = [1.0, 1.5, 2.0];

  AudioEngine? _engine;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  VoicePlayback build() {
    ref.onDispose(() {
      for (final s in _subs) {
        s.cancel();
      }
      _engine?.dispose();
    });
    return const VoicePlayback();
  }

  AudioEngine get _player {
    final existing = _engine;
    if (existing != null) return existing;
    final engine = ref.read(audioEngineFactoryProvider)();
    _subs
      ..add(
        engine.positions.listen((p) {
          if (state.messageId != null && !state.loading) {
            state = state.copyWith(position: p);
          }
        }),
      )
      ..add(
        engine.states.listen((s) {
          if (s.completed) {
            // Al terminar vuelve al principio, listo para escucharse otra vez.
            state = state.copyWith(playing: false, position: Duration.zero);
            unawaited(engine.pause());
            unawaited(engine.seek(Duration.zero));
          } else if (s.playing != state.playing && !state.loading) {
            state = state.copyWith(playing: s.playing);
          }
        }),
      );
    return _engine = engine;
  }

  /// Reproduce o pausa la nota de [message].
  Future<Result<void>> toggle(Message message) async {
    if (state.isCurrent(message.id) && !state.loading) {
      if (state.playing) {
        await _player.pause();
        state = state.copyWith(playing: false);
      } else {
        await _player.play();
        state = state.copyWith(playing: true);
      }
      return const Result.ok(null);
    }
    return _start(message, Duration.zero);
  }

  /// Salta a [fraction] (0..1) de la nota de [message].
  Future<Result<void>> seek(Message message, double fraction) async {
    final total = state.isCurrent(message.id) && state.duration > Duration.zero
        ? state.duration
        : (message.attachment?.duration ?? Duration.zero);
    final target = total * fraction.clamp(0.0, 1.0);
    if (!state.isCurrent(message.id)) return _start(message, target);
    await _player.seek(target);
    state = state.copyWith(position: target);
    return const Result.ok(null);
  }

  Future<void> cycleSpeed() async {
    final i = speeds.indexOf(state.speed);
    final next = speeds[(i + 1) % speeds.length];
    state = state.copyWith(speed: next);
    if (_engine != null) await _player.setSpeed(next);
  }

  /// Pausa lo que suene (p. ej. al empezar a grabar).
  Future<void> pause() async {
    if (!state.playing) return;
    await _player.pause();
    state = state.copyWith(playing: false);
  }

  Future<Result<void>> _start(Message message, Duration at) async {
    final url = message.attachment?.url;
    if (url == null) return const Result.err(NotFoundFailure());
    final player = _player;
    await player.pause();
    state = VoicePlayback(
      messageId: message.id,
      loading: true,
      position: at,
      duration: message.attachment?.duration ?? Duration.zero,
      speed: state.speed,
    );
    try {
      final loaded = await player.load(url);
      if (state.messageId != message.id) return const Result.ok(null);
      await player.setSpeed(state.speed);
      if (at > Duration.zero) await player.seek(at);
      state = state.copyWith(
        loading: false,
        playing: true,
        duration: loaded ?? state.duration,
      );
      await player.play();
      return const Result.ok(null);
    } catch (e) {
      state = const VoicePlayback().copyWith(speed: state.speed);
      return Result.err(NetworkFailure(cause: e));
    }
  }
}

final voicePlaybackProvider =
    NotifierProvider<VoicePlaybackController, VoicePlayback>(
      VoicePlaybackController.new,
    );
