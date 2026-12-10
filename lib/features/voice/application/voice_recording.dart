import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/errors/result.dart';
import '../../chats/application/chat_controller.dart';
import '../data/record_voice_recorder.dart' show deleteQuietly;
import '../domain/voice_recorder.dart';
import '../domain/waveform.dart';
import 'voice_playback.dart';
import 'voice_providers.dart';

/// Estado de la grabación en un chat.
class RecordingState {
  const RecordingState({
    this.active = false,
    this.locked = false,
    this.paused = false,
    this.elapsed = Duration.zero,
    this.levels = const [],
  });

  static const idle = RecordingState();

  final bool active;

  /// Bloqueada: sigue grabando sin mantener el dedo.
  final bool locked;
  final bool paused;
  final Duration elapsed;

  /// Últimos niveles (0..1) para la onda en vivo.
  final List<double> levels;

  RecordingState copyWith({
    bool? locked,
    bool? paused,
    Duration? elapsed,
    List<double>? levels,
  }) => RecordingState(
    active: active,
    locked: locked ?? this.locked,
    paused: paused ?? this.paused,
    elapsed: elapsed ?? this.elapsed,
    levels: levels ?? this.levels,
  );
}

enum RecordStart { started, denied, permanentlyDenied, failed }

/// Resultado de terminar una grabación.
sealed class RecordFinish {
  const RecordFinish();
}

/// Demasiado corta: se descartó (mantener pulsado para grabar).
class TooShort extends RecordFinish {
  const TooShort();
}

class Sent extends RecordFinish {
  const Sent(this.result);
  final Result<void> result;
}

/// Graba notas de voz: niveles para la onda, pausa, bloqueo, límite de
/// duración y envío a través de [ChatController.sendVoice].
class VoiceRecordingController extends Notifier<RecordingState> {
  VoiceRecordingController(this.chatId);

  final String chatId;

  static const minDuration = Duration(seconds: 1);
  static const liveBars = 36;

  VoiceRecorder? _recorder;
  StreamSubscription<double>? _levelsSub;
  Timer? _ticker;
  final _samples = <double>[];
  Duration _accumulated = Duration.zero;
  DateTime? _segmentStart;

  DateTime _now() => ref.read(clockProvider)();

  @override
  RecordingState build() {
    ref.onDispose(() {
      // Salir del chat a mitad de grabación la descarta.
      _ticker?.cancel();
      _levelsSub?.cancel();
      final r = _recorder;
      if (r != null) unawaited(r.cancel().whenComplete(r.dispose));
    });
    return RecordingState.idle;
  }

  Duration _elapsed() {
    final start = _segmentStart;
    return start == null
        ? _accumulated
        : _accumulated + _now().difference(start);
  }

  Future<RecordStart> start({bool locked = false}) async {
    if (state.active) return RecordStart.started;
    final access = await ref.read(micPermissionProvider).request();
    if (access == MicAccess.denied) return RecordStart.denied;
    if (access == MicAccess.permanentlyDenied) {
      return RecordStart.permanentlyDenied;
    }
    if (!ref.mounted) return RecordStart.failed;
    await ref.read(voicePlaybackProvider.notifier).pause();
    final recorder = ref.read(voiceRecorderFactoryProvider)();
    try {
      await recorder.start();
    } catch (_) {
      await recorder.dispose();
      return RecordStart.failed;
    }
    _recorder = recorder;
    _samples.clear();
    _accumulated = Duration.zero;
    _segmentStart = _now();
    state = RecordingState(active: true, locked: locked);
    _levelsSub = recorder.levels().listen((db) {
      if (state.paused) return;
      final level = Waveform.normalizeDb(db);
      _samples.add(level);
      final recent = [...state.levels, level];
      state = state.copyWith(
        levels: recent.length > liveBars
            ? recent.sublist(recent.length - liveBars)
            : recent,
      );
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) => tick());
    return RecordStart.started;
  }

  /// Actualiza el contador y corta al llegar al máximo.
  void tick() {
    if (!state.active) return;
    final elapsed = _elapsed();
    state = state.copyWith(elapsed: elapsed);
    if (elapsed >= AppLimits.voiceMaxDuration) unawaited(finish());
  }

  void lock() {
    if (state.active) state = state.copyWith(locked: true);
  }

  Future<void> pause() async {
    final r = _recorder;
    if (r == null || state.paused) return;
    await r.pause();
    _accumulated = _elapsed();
    _segmentStart = null;
    state = state.copyWith(paused: true, elapsed: _accumulated);
  }

  Future<void> resume() async {
    final r = _recorder;
    if (r == null || !state.paused) return;
    await r.resume();
    _segmentStart = _now();
    state = state.copyWith(paused: false);
  }

  void _reset() {
    _ticker?.cancel();
    _levelsSub?.cancel();
    _ticker = null;
    _levelsSub = null;
    _recorder = null;
    _segmentStart = null;
    state = RecordingState.idle;
  }

  Future<void> cancel() async {
    final r = _recorder;
    _reset();
    if (r != null) {
      await r.cancel();
      await r.dispose();
    }
  }

  /// Termina y envía. Las grabaciones de menos de 1 s se descartan.
  Future<RecordFinish> finish() async {
    final r = _recorder;
    if (r == null) return const TooShort();
    final duration = _elapsed();
    final samples = List<double>.of(_samples);
    _reset();
    if (duration < minDuration) {
      await r.cancel();
      await r.dispose();
      return const TooShort();
    }
    final path = await r.stop();
    await r.dispose();
    if (path == null) {
      return const Sent(Result.ok(null));
    }
    final voice = RecordedVoice(
      file: File(path),
      duration: duration > AppLimits.voiceMaxDuration
          ? AppLimits.voiceMaxDuration
          : duration,
      waveform: Waveform.downsample(samples),
    );
    if (!ref.mounted) {
      await deleteQuietly(voice.file);
      return const Sent(Result.ok(null));
    }
    final result = await ref
        .read(chatControllerProvider(chatId).notifier)
        .sendVoice(voice);
    return Sent(result);
  }
}

final voiceRecordingProvider = NotifierProvider.autoDispose
    .family<VoiceRecordingController, RecordingState, String>(
      VoiceRecordingController.new,
    );
