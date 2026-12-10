import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/features/chats/application/chat_controller.dart';
import 'package:zync/features/chats/application/chat_providers.dart';
import 'package:zync/features/chats/domain/message.dart';
import 'package:zync/features/voice/application/voice_playback.dart';
import 'package:zync/features/voice/application/voice_recording.dart';
import 'package:zync/features/voice/domain/audio_engine.dart';
import 'package:zync/features/voice/domain/voice_recorder.dart';
import 'package:zync/features/voice/domain/waveform.dart';

import '../../fakes.dart';

const chatId = 'direct_u1_u2';

Message voiceMessage(String id, {int ms = 12000}) => Message(
  id: id,
  chatId: chatId,
  senderId: 'u2',
  type: MessageType.voice,
  attachment: MessageAttachment(
    url: 'https://audio/$id.m4a',
    storagePath: 'chats/$chatId/voice/$id.m4a',
    mimeType: 'audio/mp4',
    sizeBytes: 100,
    durationMs: ms,
    waveform: const [0.2, 0.8, 0.5],
  ),
);

void main() {
  group('Waveform', () {
    test('normaliza dBFS a 0..1', () {
      expect(Waveform.normalizeDb(0), 1);
      expect(Waveform.normalizeDb(-25), 0.5);
      expect(Waveform.normalizeDb(-160), Waveform.minLevel);
      expect(Waveform.normalizeDb(double.negativeInfinity), Waveform.minLevel);
    });

    test('reduce a 50 barras conservando picos', () {
      final samples = List<double>.generate(500, (i) => i == 250 ? 1.0 : 0.1);
      final bars = Waveform.downsample(samples);
      expect(bars, hasLength(50));
      expect(bars.where((b) => b == 1.0), hasLength(1));
      expect(Waveform.downsample(const []), everyElement(Waveform.minLevel));
      expect(Waveform.downsample(const [0.5], count: 4), [0.5, 0.5, 0.5, 0.5]);
    });

    test('duración y vista previa', () {
      expect(Waveform.formatDuration(const Duration(seconds: 7)), '0:07');
      expect(Waveform.formatDuration(const Duration(seconds: 754)), '12:34');
      expect(voiceMessage('a', ms: 65000).preview, '🎤 Mensaje de voz (1:05)');
    });
  });

  group('Grabación', () {
    Future<(TestBackend, ProviderContainer)> setup() async {
      final backend = await TestBackend.signedInWithProfile();
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      await c.read(chatRepositoryProvider).openDirectChat('u1', 'u2');
      final subs = [
        c.listen(voiceRecordingProvider(chatId), (_, _) {}),
        c.listen(chatControllerProvider(chatId), (_, _) {}),
      ];
      addTearDown(() {
        for (final s in subs) {
          s.close();
        }
      });
      return (backend, c);
    }

    test('sin permiso no graba', () async {
      final (backend, c) = await setup();
      backend.mic.access = MicAccess.denied;
      final ctrl = c.read(voiceRecordingProvider(chatId).notifier);
      expect(await ctrl.start(), RecordStart.denied);
      backend.mic.access = MicAccess.permanentlyDenied;
      expect(await ctrl.start(), RecordStart.permanentlyDenied);
      expect(backend.recorders, isEmpty);
    });

    test('graba, descuenta pausas y envía con onda y duración', () async {
      final (backend, c) = await setup();
      final ctrl = c.read(voiceRecordingProvider(chatId).notifier);
      expect(await ctrl.start(), RecordStart.started);
      final rec = backend.recorders.single;
      final path = rec.path!;

      for (final db in [-40.0, -10.0, -25.0]) {
        rec.levelsController.add(db);
      }
      await pumpEventQueue();
      backend.clock.advance(const Duration(seconds: 3));
      ctrl.tick();
      var state = c.read(voiceRecordingProvider(chatId));
      expect(state.elapsed, const Duration(seconds: 3));
      expect(state.levels, hasLength(3));

      await ctrl.pause();
      backend.clock.advance(const Duration(seconds: 30)); // no cuenta
      await ctrl.resume();
      backend.clock.advance(const Duration(seconds: 2));

      final result = await ctrl.finish();
      expect(result, isA<Sent>());
      expect((result as Sent).result, isA<Ok<void>>());
      expect(
        rec.calls,
        containsAllInOrder(['start', 'pause', 'resume', 'stop']),
      );
      state = c.read(voiceRecordingProvider(chatId));
      expect(state.active, isFalse);

      expect(
        backend.media.uploads.single,
        matches(RegExp(r'^chats/direct_u1_u2/voice/.+\.m4a$')),
      );
      final msg =
          (await c.read(messageRepositoryProvider).watchMessages(chatId).first)
              .single;
      expect(msg.type, MessageType.voice);
      expect(msg.attachment!.durationMs, 5000);
      expect(msg.attachment!.waveform, hasLength(Waveform.bars));
      expect(msg.attachment!.waveform.reduce((a, b) => a > b ? a : b), 0.8);
      expect(File(path).existsSync(), isFalse, reason: 'se borra el temporal');
    });

    test('menos de 1 s se descarta y cancelar no envía', () async {
      final (backend, c) = await setup();
      final ctrl = c.read(voiceRecordingProvider(chatId).notifier);
      await ctrl.start();
      backend.clock.advance(const Duration(milliseconds: 400));
      expect(await ctrl.finish(), isA<TooShort>());
      expect(backend.recorders.single.calls, contains('cancel'));

      await ctrl.start(locked: true);
      expect((c.read(voiceRecordingProvider(chatId))).locked, isTrue);
      backend.clock.advance(const Duration(seconds: 5));
      await ctrl.cancel();
      expect(backend.media.uploads, isEmpty);
    });

    test('se corta y envía al llegar a 15 minutos', () async {
      final (backend, c) = await setup();
      final ctrl = c.read(voiceRecordingProvider(chatId).notifier);
      await ctrl.start(locked: true);
      backend.clock.advance(const Duration(minutes: 15, seconds: 1));
      ctrl.tick();
      await pumpEventQueue();
      final msg =
          (await c.read(messageRepositoryProvider).watchMessages(chatId).first)
              .single;
      expect(
        msg.attachment!.durationMs,
        const Duration(minutes: 15).inMilliseconds,
      );
    });
  });

  group('Reproducción', () {
    test('una nota a la vez, pausa, velocidad, salto y fin', () async {
      final backend = await TestBackend.signedInWithProfile();
      final c = backend.container();
      addTearDown(c.dispose);
      final sub = c.listen(voicePlaybackProvider, (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(voicePlaybackProvider.notifier);
      final engine = backend.engine;
      VoicePlayback state() => c.read(voicePlaybackProvider);

      await ctrl.toggle(voiceMessage('a'));
      expect(
        engine.calls,
        containsAllInOrder(['load:https://audio/a.m4a', 'speed:1.0', 'play']),
      );
      expect(state().isCurrent('a'), isTrue);
      expect(state().playing, isTrue);

      engine.positionController.add(const Duration(seconds: 6));
      await pumpEventQueue();
      expect(state().progress, 0.5);

      await ctrl.toggle(voiceMessage('a'));
      expect(state().playing, isFalse);

      await ctrl.cycleSpeed();
      expect(state().speed, 1.5);
      expect(engine.calls.last, 'speed:1.5');

      // Otra nota reemplaza a la anterior y conserva la velocidad.
      engine.calls.clear();
      await ctrl.seek(voiceMessage('b', ms: 10000), 0.5);
      expect(
        engine.calls,
        containsAllInOrder([
          'load:https://audio/b.m4a',
          'speed:1.5',
          'seek:5000',
          'play',
        ]),
      );
      expect(state().isCurrent('b'), isTrue);

      engine.stateController.add(
        const EngineState(playing: false, completed: true),
      );
      await pumpEventQueue();
      expect(state().playing, isFalse);
      expect(state().position, Duration.zero);

      await ctrl.cycleSpeed();
      await ctrl.cycleSpeed();
      expect(state().speed, 1.0);
    });
  });
}
