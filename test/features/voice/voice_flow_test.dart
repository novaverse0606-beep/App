import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/features/voice/domain/voice_recorder.dart';

import '../chats/chat_flow_test.dart' show chatId, launch, seededBackend;

Future<void> openChat(WidgetTester tester) async {
  await tester.tap(find.text('Beto Ruiz'));
  await tester.pumpAndSettle();
}

/// Deja avanzar la E/S real de archivos (tamaño y borrado del temporal),
/// que en las pruebas de widgets no corre sola.
Future<void> flushIo(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// El punto de grabación late: no se usa `pumpAndSettle` mientras graba.
Future<void> settleShort(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('tocar el micrófono graba bloqueado y envía la nota', (
    tester,
  ) async {
    final backend = await seededBackend();
    await launch(tester, backend);
    await openChat(tester);

    expect(find.bySemanticsLabel('Grabar nota de voz'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await settleShort(tester);
    expect(find.byTooltip('Descartar nota de voz'), findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);

    backend.recorders.single.levelsController
      ..add(-20)
      ..add(-5);
    backend.clock.advance(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('0:04'), findsOneWidget);

    // Pausar y continuar.
    await tester.tap(find.byTooltip('Pausar grabación'));
    await settleShort(tester);
    expect(find.byTooltip('Continuar grabando'), findsOneWidget);
    await tester.tap(find.byTooltip('Continuar grabando'));
    await settleShort(tester);

    await tester.tap(find.bySemanticsLabel('Enviar'));
    await flushIo(tester);
    final docs = await backend.db
        .collection('chats/$chatId/messages')
        .where('type', isEqualTo: 'voice')
        .get();
    final data = docs.docs.single.data();
    expect((data['attachment'] as Map)['durationMs'], 4000);
    expect(find.text('0:04'), findsOneWidget, reason: 'duración en la burbuja');
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

    final chat = (await backend.db.doc('chats/$chatId').get()).data()!;
    expect((chat['lastMessage'] as Map)['preview'], '🎤 Mensaje de voz (0:04)');
  });

  testWidgets('mantener, deslizar a la izquierda cancela; soltar envía', (
    tester,
  ) async {
    final backend = await seededBackend();
    await launch(tester, backend);
    await openChat(tester);
    final mic = find.byIcon(Icons.mic_rounded);

    // Deslizar para cancelar.
    var gesture = await tester.startGesture(tester.getCenter(mic));
    await tester.pump(const Duration(milliseconds: 600));
    await settleShort(tester);
    expect(find.text('Desliza para cancelar'), findsOneWidget);
    await gesture.moveBy(const Offset(-150, 0));
    await settleShort(tester);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Desliza para cancelar'), findsNothing);
    expect(backend.recorders.single.calls, contains('cancel'));

    // Mantener y soltar: envía.
    gesture = await tester.startGesture(tester.getCenter(mic));
    await tester.pump(const Duration(milliseconds: 600));
    await settleShort(tester);
    backend.clock.advance(const Duration(seconds: 2));
    await gesture.up();
    await flushIo(tester);
    expect(backend.media.uploads.single, contains('/voice/'));
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('permiso denegado para siempre ofrece abrir ajustes', (
    tester,
  ) async {
    final backend = await seededBackend();
    backend.mic.access = MicAccess.permanentlyDenied;
    await launch(tester, backend);
    await openChat(tester);
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Micrófono desactivado'), findsOneWidget);
    await tester.tap(find.text('Abrir ajustes'));
    await tester.pumpAndSettle();
    expect(backend.mic.settingsOpened, 1);
  });

  testWidgets('reproducir una nota recibida y cambiar velocidad', (
    tester,
  ) async {
    final backend = await seededBackend();
    await backend.db.doc('chats/$chatId/messages/v1').set({
      'senderId': 'u2',
      'type': 'voice',
      'text': null,
      'enc': 'none',
      'attachment': {
        'url': 'https://audio/v1.m4a',
        'storagePath': 'chats/$chatId/voice/v1.m4a',
        'mimeType': 'audio/mp4',
        'sizeBytes': 1000,
        'durationMs': 12000,
        'waveform': [0.1, 0.9, 0.4],
      },
      'reactions': <String, String>{},
      'keywords': <String>[],
      'deletedForAll': false,
      'deletedFor': <String>[],
      'createdAt': Timestamp.now(),
    });
    await launch(tester, backend);
    await openChat(tester);
    expect(find.text('0:12'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pumpAndSettle();
    expect(backend.engine.calls, contains('load:https://audio/v1.m4a'));
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

    backend.engine.positionController.add(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('0:03'), findsOneWidget);

    await tester.tap(find.text('1×'));
    await tester.pumpAndSettle();
    expect(find.text('1,5×'), findsOneWidget);
    expect(backend.engine.calls.last, 'speed:1.5');

    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });
}
