import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/app/app.dart';
import 'package:zync/features/splash/presentation/splash_screen.dart';

import '../../fakes.dart';

const chatId = 'direct_u1_u2';

/// Ana (u1) tiene un chat con Beto (u2) con dos mensajes sin leer.
Future<TestBackend> seededBackend() async {
  final backend = await TestBackend.signedInWithProfile();
  final db = backend.db;
  await db.doc('users/u2').set({
    'username': 'beto',
    'displayName': 'Beto Ruiz',
    'bio': '',
    'searchKeys': ['b', 'be', 'bet', 'beto', 'r', 'ru', 'rui', 'ruiz'],
  });
  await db.doc('users/u3').set({
    'username': 'carla',
    'displayName': 'Carla',
    'bio': '',
    'searchKeys': ['c', 'ca', 'car', 'carl', 'carla'],
  });
  final now = DateTime.now();
  final t1 = Timestamp.fromDate(now.subtract(const Duration(minutes: 3)));
  final t2 = Timestamp.fromDate(now.subtract(const Duration(minutes: 2)));
  await db.doc('chats/$chatId').set({
    'type': 'direct',
    'members': ['u1', 'u2'],
    'admins': <String>[],
    'createdBy': 'u2',
    'createdAt': t1,
    'lastMessage': {
      'id': 'm2',
      'senderId': 'u2',
      'type': 'text',
      'preview': '¿Vienes mañana?',
      'createdAt': t2,
    },
    'lastMessageAt': t2,
    'memberState': <String, Object?>{},
    'typing': <String, Object?>{},
    'unread': {'u1': 2},
    'pinnedMessageIds': <String>[],
  });
  Map<String, Object?> msg(String text, Timestamp at) => {
    'senderId': 'u2',
    'type': 'text',
    'text': text,
    'enc': 'none',
    'reactions': <String, String>{},
    'keywords': <String>[],
    'deletedForAll': false,
    'deletedFor': <String>[],
    'createdAt': at,
  };
  await db.doc('chats/$chatId/messages/m1').set(msg('¡Hola Ana!', t1));
  await db.doc('chats/$chatId/messages/m2').set(msg('¿Vienes mañana?', t2));
  return backend;
}

Future<void> launch(WidgetTester tester, TestBackend backend) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(overrides: backend.overrides, child: const ZyncApp()),
  );
  await tester.pump(SplashScreen.duration);
  await tester.pumpAndSettle();
}

Future<Map<String, Object?>> chatDoc(TestBackend b) async =>
    (await b.db.doc('chats/$chatId').get()).data()!;

void main() {
  testWidgets('lista → conversación → enviar, reaccionar y eliminar', (
    tester,
  ) async {
    final backend = await seededBackend();
    await launch(tester, backend);

    // Lista de chats con nombre, vista previa y no leídos.
    expect(find.text('Beto Ruiz'), findsOneWidget);
    expect(find.text('¿Vienes mañana?'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Beto Ruiz, 2 sin leer')),
      findsOneWidget,
    );

    // Al recibir el mensaje en la lista se confirma la entrega.
    final state = (await chatDoc(backend))['memberState'] as Map;
    expect((state['u1'] as Map)['deliveredAt'], isNotNull);

    await tester.tap(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¡Hola Ana!'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect((await chatDoc(backend))['unread'], {'u1': 0});

    // Enviar.
    await tester.enterText(
      find.widgetWithText(TextField, 'Mensaje'),
      '¡Claro! ¿A qué hora?',
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('¡Claro! ¿A qué hora?'), findsOneWidget);
    final last = (await chatDoc(backend))['lastMessage'] as Map;
    expect(last['preview'], '¡Claro! ¿A qué hora?');
    expect(last['senderId'], 'u1');

    // Reaccionar a un mensaje de Beto.
    await tester.longPress(find.textContaining('¡Hola Ana!'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Reaccionar con ❤️'));
    await tester.pumpAndSettle();
    final m1 = (await backend.db.doc('chats/$chatId/messages/m1').get())
        .data()!;
    expect(m1['reactions'], {'u1': '❤️'});
    expect(find.text('❤️'), findsOneWidget);

    // Responder desde el menú.
    await tester.longPress(find.textContaining('¿Vienes mañana?').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Responder'));
    await tester.pumpAndSettle();
    expect(
      find.text('Beto Ruiz'),
      findsWidgets,
      reason: 'cita en el compositor',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Mensaje'), 'Sí');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    final reply =
        (await backend.db
                .collection('chats/$chatId/messages')
                .where('text', isEqualTo: 'Sí')
                .get())
            .docs
            .single
            .data();
    expect((reply['replyTo'] as Map)['messageId'], 'm2');

    // Eliminar para todos un mensaje propio.
    await tester.longPress(find.textContaining('¡Claro! ¿A qué hora?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar para todos'));
    await tester.pumpAndSettle();
    expect(find.text('Eliminaste este mensaje'), findsOneWidget);
    expect(find.textContaining('¡Claro! ¿A qué hora?'), findsNothing);
  });

  testWidgets('nuevo chat: buscar persona y abrir conversación', (
    tester,
  ) async {
    final backend = await seededBackend();
    await launch(tester, backend);

    await tester.tap(find.byTooltip('Nuevo chat'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'car');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('@carla'), findsOneWidget);
    expect(
      find.text('Ana López'),
      findsNothing,
      reason: 'no aparece uno mismo',
    );

    await tester.tap(find.text('Carla'));
    await tester.pumpAndSettle();
    expect(find.text('Di hola 👋'), findsOneWidget);
    expect((await backend.db.doc('chats/direct_u1_u3').get()).exists, isTrue);

    // El chat vacío no aparece en la lista hasta que haya mensajes.
    await tester.enterText(
      find.widgetWithText(TextField, 'Mensaje'),
      'Hola Carla',
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Carla'), findsOneWidget);
    expect(find.text('Tú: Hola Carla'), findsOneWidget);
  });

  testWidgets('archivar, fijar y destacar', (tester) async {
    final backend = await seededBackend();
    await launch(tester, backend);

    await tester.longPress(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archivar'));
    await tester.pumpAndSettle();
    expect(find.text('Archivados'), findsOneWidget);
    expect(find.text('Beto Ruiz'), findsNothing);

    await tester.tap(find.text('Archivados'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desarchivar'));
    await tester.pumpAndSettle();
    expect(find.text('No hay chats archivados'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('¡Hola Ana!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fijar'));
    await tester.pumpAndSettle();
    expect(find.text('Mensaje fijado'), findsOneWidget);

    await tester.longPress(find.textContaining('¡Hola Ana!').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Destacar'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Mensajes destacados'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¡Hola Ana!'), findsOneWidget);
    expect(find.text('Beto Ruiz'), findsOneWidget);
  });
}
