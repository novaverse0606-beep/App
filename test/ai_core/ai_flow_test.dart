import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/ai_core/ai_core.dart';
import 'package:zync/ai_core/presentation/ai_settings_screen.dart';
import 'package:zync/ai_core/presentation/assistant_screen.dart';
import 'package:zync/ai_core/presentation/memories_screen.dart';
import 'package:zync/core/errors/app_failure.dart';
import 'package:zync/core/errors/result.dart';

import '../fakes.dart';
import '../features/chats/chat_flow_test.dart'
    show chatId, launch, seededBackend;

Future<void> seedMemories(TestBackend b) async {
  final entries = b.db.collection('aiMemory/u1/entries');
  await entries.doc('e1').set({
    'text': 'Le gusta el café de especialidad',
    'kind': 'preference',
    'embedding': [0.1],
    'source': {
      'chatId': chatId,
      'messageIds': ['m1'],
    },
    'createdAt': Timestamp.now(),
    'lastUsedAt': null,
  });
  await entries.doc('e2').set({
    'text': 'Trabaja como diseñadora',
    'kind': 'fact',
    'embedding': [0.2],
    'source': null,
    'createdAt': Timestamp.now(),
    'lastUsedAt': null,
  });
}

Future<void> enableAi(TestBackend b, {Set<String> chats = const {}}) =>
    b.db.doc('users/u1/private/ai').set({
      'enabled': true,
      'learningEnabled': true,
      'transcriptionEnabled': true,
      'authorizedChatIds': chats.toList(),
      'includeOthersMessages': false,
    });

void main() {
  group('repositorios y controladores', () {
    test('ajustes: desactivado por defecto y guardado completo', () async {
      final b = await seededBackend();
      final c = await b.readyContainer();
      addTearDown(c.dispose);
      final sub = c.listen(aiSettingsProvider, (_, _) {});
      addTearDown(sub.close);
      final initial = await c.read(aiSettingsProvider.future);
      expect(initial.enabled, isFalse);
      expect(initial.authorizedChatIds, isEmpty);

      await c
          .read(aiSettingsControllerProvider.notifier)
          .save(initial.copyWith(enabled: true, authorizedChatIds: {'b', 'a'}));
      final doc = (await b.db.doc('users/u1/private/ai').get()).data()!;
      expect(doc['enabled'], isTrue);
      expect(doc['authorizedChatIds'], ['a', 'b']);
      expect(doc['includeOthersMessages'], isFalse);
      expect(doc.containsKey('updatedAt'), isTrue);
    });

    test('revocar un chat borra sus recuerdos; autorizar aprende', () async {
      final b = await seededBackend();
      await seedMemories(b);
      await enableAi(b);
      final c = await b.readyContainer();
      addTearDown(c.dispose);
      final sub = c.listen(aiSettingsProvider, (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(aiSettingsControllerProvider.notifier);

      var s = await c.read(aiSettingsProvider.future);
      await ctrl.setChatAuthorized(s, chatId, authorized: true);
      expect(b.ai.calls, ['learn:$chatId']);
      await Future<void>.delayed(Duration.zero);

      s = c.read(aiSettingsProvider).value!;
      expect(s.authorizedChatIds, {chatId});
      await ctrl.setChatAuthorized(s, chatId, authorized: false);
      final left = await b.db.collection('aiMemory/u1/entries').get();
      expect(left.docs.map((d) => d.id), ['e2']);
    });

    test('borrar todos los recuerdos', () async {
      final b = await seededBackend();
      await seedMemories(b);
      final c = await b.readyContainer();
      addTearDown(c.dispose);
      expect(
        await c.read(memoryRepositoryProvider).deleteAll('u1'),
        isA<Ok<void>>(),
      );
      expect((await b.db.collection('aiMemory/u1/entries').get()).size, 0);
    });

    test('asistente: historial, recuerdos usados y errores', () async {
      final b = await seededBackend();
      final c = await b.readyContainer();
      addTearDown(c.dispose);
      final sub = c.listen(assistantControllerProvider, (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(assistantControllerProvider.notifier);
      b.ai.reply = const AssistantReply(answer: 'Café', memoryIds: ['e1']);
      await ctrl.send('¿Qué me gusta?');
      await ctrl.send('¿Y algo más?');
      expect(b.ai.calls, ['ask:¿Qué me gusta?:0', 'ask:¿Y algo más?:2']);
      var state = c.read(assistantControllerProvider);
      expect(state.turns, hasLength(4));
      expect(state.turns[1].memoriesUsed, 1);

      b.ai.failure = const ValidationFailure('Límite diario');
      final r = await ctrl.send('Otra');
      expect(r, isA<Err<void>>());
      state = c.read(assistantControllerProvider);
      expect(state.turns.last.failed, isTrue);
      expect(state.busy, isFalse);
    });
  });

  testWidgets('asistente: activar con consentimiento y preguntar', (
    tester,
  ) async {
    final b = await seededBackend();
    b.ai.reply = const AssistantReply(
      answer: 'Te gusta el café de especialidad.',
      memoryIds: ['e1'],
    );
    await launch(tester, b);
    await tester.tap(find.byTooltip('Asistente'));
    await tester.pumpAndSettle();
    expect(find.byType(AssistantScreen), findsOneWidget);
    expect(find.text('Tu asistente personal'), findsOneWidget);

    await tester.tap(find.text('Activar asistente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('no se usan para entrenar'), findsOneWidget);
    await tester.tap(find.text('Acepto y activar'));
    await tester.pumpAndSettle();
    expect(
      (await b.db.doc('users/u1/private/ai').get()).data()!['enabled'],
      isTrue,
    );
    // Lo demás sigue desactivado.
    expect(
      (await b.db.doc('users/u1/private/ai').get()).data()!['learningEnabled'],
      isFalse,
    );

    await tester.tap(find.text(AssistantScreen.suggestions.first));
    await tester.pumpAndSettle();
    expect(find.text('Te gusta el café de especialidad.'), findsOneWidget);
    expect(find.text('Usó 1 recuerdo'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Gracias');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    expect(b.ai.calls.last, 'ask:Gracias:2');
  });

  testWidgets('ajustes de IA: autorizar chat, aprender y ver recuerdos', (
    tester,
  ) async {
    final b = await seededBackend();
    await enableAi(b);
    await seedMemories(b);
    await launch(tester, b);
    await tester.tap(find.text('Perfil').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Asistente IA'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Asistente IA'));
    await tester.pumpAndSettle();
    expect(find.byType(AiSettingsScreen), findsOneWidget);

    // Autorizar el chat con Beto.
    await tester.scrollUntilVisible(
      find.text('Beto Ruiz'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();
    expect(b.ai.calls, contains('learn:$chatId'));
    expect(
      (await b.db.doc('users/u1/private/ai').get())
          .data()!['authorizedChatIds'],
      [chatId],
    );
    // Deja que se oculte el aviso para no tapar la lista.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Aprender ahora'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Aprender ahora'));
    await tester.pumpAndSettle();
    expect(find.text('Se añadieron 2 recuerdos'), findsOneWidget);

    await tester.tap(find.text('Recuerdos'));
    await tester.pumpAndSettle();
    expect(find.byType(MemoriesScreen), findsOneWidget);
    expect(find.text('Le gusta el café de especialidad'), findsOneWidget);
    expect(find.textContaining('De Beto Ruiz'), findsOneWidget);
    expect(find.textContaining('Añadido por ti'), findsOneWidget);

    // Borrar uno.
    await tester.tap(find.byTooltip('Borrar recuerdo').first);
    await tester.pumpAndSettle();
    expect((await b.db.collection('aiMemory/u1/entries').get()).size, 1);

    // Añadir uno a mano.
    await tester.tap(find.byTooltip('Añadir recuerdo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Prefiero el té');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(b.ai.calls.last, 'remember:Prefiero el té');

    // Borrar todos.
    await tester.tap(find.byTooltip('Borrar todos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrar todo'));
    await tester.pumpAndSettle();
    expect((await b.db.collection('aiMemory/u1/entries').get()).size, 0);
    expect(find.text('Sin recuerdos'), findsOneWidget);
  });

  testWidgets('notas de voz: transcribir desde el menú y ver el texto', (
    tester,
  ) async {
    final b = await seededBackend();
    await enableAi(b);
    await b.db.doc('chats/$chatId/messages/v1').set({
      'senderId': 'u2',
      'type': 'voice',
      'text': null,
      'enc': 'none',
      'attachment': {
        'url': 'https://example.test/v1.m4a',
        'storagePath': 'chats/$chatId/voice/v1.m4a',
        'mimeType': 'audio/mp4',
        'sizeBytes': 100,
        'durationMs': 4000,
        'waveform': [0.2, 0.5, 0.8],
      },
      'reactions': <String, String>{},
      'keywords': <String>[],
      'deletedForAll': false,
      'deletedFor': <String>[],
      'createdAt': Timestamp.now(),
    });
    await launch(tester, b);
    await tester.tap(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();

    final voice = find.byKey(const ValueKey('v1'));
    expect(voice, findsOneWidget);
    await tester.longPress(voice);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transcribir'));
    await tester.pumpAndSettle();
    expect(b.ai.calls, ['transcribe:$chatId/v1']);

    // El servidor escribe la transcripción en el mensaje.
    await b.db.doc('chats/$chatId/messages/v1').update({
      'transcript': {'status': 'done', 'text': 'Llego en diez minutos'},
    });
    await tester.pumpAndSettle();
    expect(find.text('Llego en diez minutos'), findsOneWidget);
  });
}
