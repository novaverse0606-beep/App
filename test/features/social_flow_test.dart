import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'chats/chat_flow_test.dart' show chatId, launch, seededBackend;

/// Avanza fotogramas sin esperar a que terminen animaciones en bucle
/// (la barra de progreso de las historias avanzaría hasta cerrarse).
Future<void> settle(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('contactos: buscar, agregar, ver perfil y escribir', (
    tester,
  ) async {
    final backend = await seededBackend();
    await launch(tester, backend);
    await openTab(tester, 'Contactos');
    expect(find.text('Sin contactos todavía'), findsOneWidget);

    await tester.tap(find.text('Agregar contacto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bet');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Agregar a Beto Ruiz'));
    await tester.pumpAndSettle();
    expect((await backend.db.doc('users/u1/contacts/u2').get()).exists, isTrue);
    expect(find.byTooltip('Ya es tu contacto'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Beto Ruiz'), findsOneWidget);
    await tester.tap(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();
    expect(find.text('@beto'), findsOneWidget);
    expect(find.text('Quitar de contactos'), findsOneWidget);

    await tester.tap(find.text('Enviar mensaje'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¡Hola Ana!'), findsOneWidget);

    // Desde la conversación, la cabecera abre el perfil.
    await tester.tap(find.text('Beto Ruiz').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar de contactos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(
      (await backend.db.doc('users/u1/contacts/u2').get()).exists,
      isFalse,
    );
    expect(find.text('Agregar a contactos'), findsOneWidget);
  });

  testWidgets('grupos: crear, ver información y nombrar administrador', (
    tester,
  ) async {
    final backend = await seededBackend();
    await launch(tester, backend);

    await tester.tap(find.byTooltip('Nuevo chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo grupo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'car');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carla'));
    await tester.pumpAndSettle();
    expect(find.text('1 seleccionado'), findsOneWidget);
    await tester.tap(find.byTooltip('Siguiente'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre del grupo'),
      'Amigos',
    );
    await tester.tap(find.text('Crear grupo'));
    await tester.pumpAndSettle();

    final groups = await backend.db
        .collection('chats')
        .where('type', isEqualTo: 'group')
        .get();
    final group = groups.docs.single;
    expect(group.data()['members'], ['u1', 'u3']);
    expect(group.data()['admins'], ['u1']);
    // Abre la conversación del grupo, con compositor.
    expect(find.text('Amigos'), findsOneWidget);
    expect(find.text('2 miembros'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Mensaje'), findsOneWidget);

    await tester.tap(find.text('Amigos'));
    await tester.pumpAndSettle();
    expect(find.text('Info. del grupo'), findsOneWidget);
    expect(find.text('Tú'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);

    await tester.tap(find.text('Carla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nombrar administrador'));
    await tester.pumpAndSettle();
    expect((await group.reference.get()).data()!['admins'], ['u1', 'u3']);
    expect(find.text('Admin'), findsNWidgets(2));
  });

  testWidgets('avisos de sistema en la lista y en el chat', (tester) async {
    final backend = await seededBackend();
    final at = Timestamp.now();
    await backend.db.doc('chats/g1').set({
      'type': 'group',
      'title': 'Viaje',
      'members': ['u1', 'u2'],
      'admins': ['u2'],
      'createdBy': 'u2',
      'createdAt': at,
      'lastMessage': {
        'id': 's1',
        'senderId': 'u2',
        'type': 'system',
        'preview': 'Beto añadió a Ana López',
        'createdAt': at,
        'system': {
          'action': 'added',
          'targets': ['u1'],
        },
      },
      'lastMessageAt': at,
      'memberState': <String, Object?>{},
      'typing': <String, Object?>{},
      'unread': <String, Object?>{},
      'pinnedMessageIds': <String>[],
    });
    await backend.db.doc('chats/g1/messages/s1').set({
      'senderId': 'u2',
      'type': 'system',
      'system': {
        'action': 'added',
        'targets': ['u1'],
      },
      'reactions': <String, String>{},
      'deletedForAll': false,
      'deletedFor': <String>[],
      'createdAt': at,
    });
    await launch(tester, backend);
    expect(find.text('Beto Ruiz te añadió'), findsOneWidget);
    await tester.tap(find.text('Viaje'));
    await tester.pumpAndSettle();
    expect(find.text('Beto Ruiz te añadió'), findsOneWidget);
  });

  testWidgets('canal público: explorar, leer y unirse', (tester) async {
    final backend = await seededBackend();
    final at = Timestamp.now();
    await backend.db.doc('chats/tech').set({
      'type': 'channel',
      'title': 'Tech News',
      'isPublic': true,
      'searchKeys': ['t', 'te', 'tec', 'tech', 'n', 'ne', 'new', 'news'],
      'members': ['u2'],
      'admins': ['u2'],
      'createdBy': 'u2',
      'createdAt': at,
      'lastMessageAt': at,
      'memberState': <String, Object?>{},
      'typing': <String, Object?>{},
      'unread': <String, Object?>{},
      'pinnedMessageIds': <String>[],
    });
    await backend.db.doc('chats/tech/messages/p1').set({
      'senderId': 'u2',
      'type': 'text',
      'text': 'Nueva versión publicada',
      'enc': 'none',
      'reactions': <String, String>{},
      'keywords': <String>[],
      'deletedForAll': false,
      'deletedFor': <String>[],
      'createdAt': at,
    });
    await launch(tester, backend);

    await tester.tap(find.byTooltip('Nuevo chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explorar canales públicos'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tech');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 suscriptor'), findsOneWidget);
    await tester.tap(find.text('Tech News'));
    await tester.pumpAndSettle();

    // Vista previa: se lee sin ser miembro.
    expect(find.textContaining('Nueva versión publicada'), findsOneWidget);
    await tester.tap(find.text('Unirse al canal'));
    await tester.pumpAndSettle();
    expect((await backend.db.doc('chats/tech').get()).data()!['members'], [
      'u2',
      'u1',
    ]);
    expect(
      find.text('Solo los administradores pueden publicar en este canal.'),
      findsOneWidget,
    );
  });

  testWidgets('historias: ver, responder y publicar', (tester) async {
    final backend = await seededBackend();
    final t = backend.clock.now;
    await backend.db.doc('stories/sb').set({
      'authorId': 'u2',
      'type': 'text',
      'text': 'Buenos días',
      'background': 0xFF303030,
      'audience': 'contacts',
      'viewerIds': ['u1'],
      'createdAt': Timestamp.fromDate(t),
      'expiresAt': Timestamp.fromDate(t.add(const Duration(hours: 20))),
    });
    await launch(tester, backend);
    await openTab(tester, 'Historias');
    expect(find.text('RECIENTES'), findsOneWidget);
    expect(find.text('Toca para añadir una historia'), findsOneWidget);

    await tester.tap(find.text('Beto Ruiz'));
    await settle(tester);
    expect(find.text('Buenos días'), findsOneWidget);
    expect(
      (await backend.db.doc('stories/sb/viewers/u1').get()).exists,
      isTrue,
    );

    // Responder pausa la historia y envía un mensaje privado.
    await tester.enterText(find.byType(TextField), '¡Igualmente!');
    await settle(tester, 3);
    await tester.tap(find.byTooltip('Enviar respuesta'));
    await settle(tester);
    final reply =
        (await backend.db
                .collection('chats/$chatId/messages')
                .where('text', isEqualTo: '¡Igualmente!')
                .get())
            .docs
            .single
            .data();
    expect((reply['replyTo'] as Map)['storyId'], 'sb');

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    // Espera a que desaparezca el aviso "Respuesta enviada".
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('VISTAS'), findsOneWidget);
    expect(find.text('RECIENTES'), findsNothing);

    // Publicar una historia de texto.
    await tester.tap(find.byTooltip('Nueva historia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Texto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mi día');
    await tester.pump();
    await tester.tap(find.byTooltip('Publicar'));
    await tester.pumpAndSettle();
    final mine = await backend.db
        .collection('stories')
        .where('authorId', isEqualTo: 'u1')
        .get();
    expect(mine.docs.single.data()['text'], 'Mi día');
    expect(find.textContaining('1 historia'), findsOneWidget);
  });
}
