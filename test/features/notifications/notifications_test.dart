import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/features/activity/presentation/activity_screen.dart';
import 'package:zync/features/chats/presentation/chat_screen.dart';
import 'package:zync/features/notifications/application/notification_providers.dart';
import 'package:zync/features/notifications/domain/activity_item.dart';
import 'package:zync/features/notifications/domain/notification_settings.dart';
import 'package:zync/features/notifications/domain/push_messaging.dart';
import 'package:zync/features/profile/presentation/user_profile_screen.dart';
import 'package:zync/features/settings/application/settings_providers.dart';
import 'package:zync/shared/widgets/widgets.dart';

import '../../fakes.dart';
import '../chats/chat_flow_test.dart' show chatId, launch, seededBackend;

Future<void> seedActivity(TestBackend b) async {
  final now = DateTime.now();
  Timestamp ago(int min) =>
      Timestamp.fromDate(now.subtract(Duration(minutes: min)));
  final items = b.db.collection('notifications/u1/items');
  await items.doc('reaction_m1_u2').set({
    'type': 'reaction',
    'actorId': 'u2',
    'chatId': chatId,
    'messageId': 'm1',
    'emoji': '🔥',
    'preview': 'Hola Ana',
    'read': false,
    'createdAt': ago(1),
  });
  await items.doc('contact_added_u3').set({
    'type': 'contact_added',
    'actorId': 'u3',
    'read': false,
    'createdAt': ago(5),
  });
  await items.doc('group_added_g1').set({
    'type': 'group_added',
    'actorId': 'u2',
    'chatId': 'g1',
    'title': 'Equipo',
    'read': true,
    'createdAt': ago(60),
  });
  // Tipo desconocido (versión futura): se ignora.
  await items.doc('x').set({
    'type': 'mention_v2',
    'actorId': 'u2',
    'read': false,
    'createdAt': ago(2),
  });
}

void main() {
  group('PushMessage.route', () {
    test('con chat → chat, contacto → perfil, resto → Actividad', () {
      expect(
        const PushMessage(data: {'type': 'message', 'chatId': 'c1'}).route,
        '/chat/c1',
      );
      expect(
        const PushMessage(data: {'type': 'contact_added', 'actorId': 'u9'})
            .route,
        '/user/u9',
      );
      expect(
        const PushMessage(data: {'type': 'reaction', 'chatId': 'c1'}).route,
        '/chat/c1',
      );
      expect(const PushMessage(data: {'type': 'message'}).route, '/activity');
    });
  });

  group('repositorio de actividad', () {
    test(
      'ordena por fecha, ignora tipos desconocidos y marca leídos',
      () async {
        final b = await seededBackend();
        await seedActivity(b);
        final c = await b.readyContainer();
        addTearDown(c.dispose);
        final sub = c.listen(activityProvider, (_, _) {});
        addTearDown(sub.close);
        await Future<void>.delayed(Duration.zero);
        var items = await c.read(activityProvider.future);
        expect(items.map((i) => i.id), [
          'reaction_m1_u2',
          'contact_added_u3',
          'group_added_g1',
        ]);
        expect(items.first.type, ActivityType.reaction);
        expect(items.first.emoji, '🔥');
        expect(c.read(unreadActivityCountProvider), 2);

        final repo = c.read(activityRepositoryProvider);
        expect(await repo.markRead('u1', ['reaction_m1_u2']), isA<Ok<void>>());
        expect(await repo.delete('u1', 'group_added_g1'), isA<Ok<void>>());
        await Future<void>.delayed(Duration.zero);
        items = c.read(activityProvider).value!;
        expect(items.map((i) => i.id), ['reaction_m1_u2', 'contact_added_u3']);
        expect(c.read(unreadActivityCountProvider), 1);
      },
    );

    test('textos de actividad', () {
      const base = ActivityItem(
        id: 'a',
        type: ActivityType.reaction,
        actorId: 'u2',
        read: false,
        emoji: '❤️',
      );
      expect(describeActivity(base), 'reaccionó ❤️ a tu mensaje');
      expect(
        describeActivity(
          const ActivityItem(
            id: 'b',
            type: ActivityType.groupAdded,
            actorId: 'u2',
            read: false,
            title: 'Equipo',
          ),
        ),
        'te añadió a «Equipo»',
      );
      expect(
        activityRoute(
          const ActivityItem(
            id: 'c',
            type: ActivityType.contactAdded,
            actorId: 'u3',
            read: false,
          ),
        ),
        '/user/u3',
      );
    });
  });

  test('ajustes de notificación: valores por defecto y guardado', () async {
    final b = await seededBackend();
    final c = await b.readyContainer();
    addTearDown(c.dispose);
    final sub = c.listen(notificationSettingsProvider, (_, _) {});
    addTearDown(sub.close);
    expect(
      await c.read(notificationSettingsProvider.future),
      NotificationSettings.defaults,
    );
    await c
        .read(settingsRepositoryProvider)
        .saveNotifications(
          'u1',
          const NotificationSettings(groups: false, preview: false),
        );
    final doc = (await b.db.doc('users/u1/private/settings').get()).data()!;
    expect(doc['notifications'], {
      'messages': true,
      'groups': false,
      'activity': true,
      'preview': false,
    });
  });

  testWidgets('registra el dispositivo y muestra push en primer plano', (
    tester,
  ) async {
    final b = await seededBackend();
    await launch(tester, b);

    expect(b.push.calls, containsAll(['permission', 'register']));
    final device = (await b.db.doc('users/u1/devices/device-1').get()).data()!;
    expect(device['fid'], 'fid-1');
    expect(device['platform'], isNotEmpty);

    // FCM rota el identificador: se actualiza el mismo documento.
    b.push.registered.add('fid-2');
    await tester.pumpAndSettle();
    expect(
      (await b.db.doc('users/u1/devices/device-1').get()).data()!['fid'],
      'fid-2',
    );

    const message = PushMessage(
      title: 'Beto Ruiz',
      body: 'Hola',
      data: {'type': 'message', 'chatId': chatId},
    );
    b.push.foreground.add(message);
    await tester.pumpAndSettle();
    expect(b.notifier.shown, hasLength(1));

    // Tocar la notificación abre el chat…
    b.notifier.onTap!(message);
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);

    // …y con el chat abierto ya no se muestran sus mensajes.
    b.push.foreground.add(message);
    await tester.pumpAndSettle();
    expect(b.notifier.shown, hasLength(1));

    // Uno de otro chat sí.
    b.push.foreground.add(
      const PushMessage(data: {'type': 'message', 'chatId': 'otro'}),
    );
    await tester.pumpAndSettle();
    expect(b.notifier.shown, hasLength(2));
  });

  testWidgets('sin permiso de notificaciones la app sigue funcionando', (
    tester,
  ) async {
    final b = await seededBackend();
    b.push.grant = false;
    await launch(tester, b);
    expect(b.push.calls, contains('permission'));
    // Se registra igual (FCM lo permite); el sistema no mostrará avisos.
    expect(find.text('Beto Ruiz'), findsOneWidget);
  });

  testWidgets('pestaña Actividad: insignia, abrir y marcar todo', (
    tester,
  ) async {
    final b = await seededBackend();
    await seedActivity(b);
    await b.db.doc('notifications/u1/items/story_reply_m9').set({
      'type': 'story_reply',
      'actorId': 'u2',
      'chatId': chatId,
      'storyId': 's1',
      'preview': '¡Qué buena foto!',
      'read': false,
      'createdAt': Timestamp.fromDate(
        DateTime.now().subtract(const Duration(minutes: 30)),
      ),
    });
    await launch(tester, b);

    // Insignia con 3 sin leer en la pestaña (Chats tiene 2).
    expect(
      find.descendant(
        of: find.byType(ZyncNavigationBar),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Actividad').last);
    await tester.pumpAndSettle();
    expect(find.byType(ActivityScreen), findsOneWidget);
    expect(find.text('NUEVAS'), findsOneWidget);
    expect(find.text('ANTERIORES'), findsOneWidget);
    expect(find.textContaining('te agregó a sus contactos'), findsOneWidget);
    expect(find.textContaining('te añadió a «Equipo»'), findsOneWidget);
    expect(find.text('Hola Ana'), findsOneWidget);
    expect(find.textContaining('respondió a tu historia'), findsOneWidget);

    // Tocar la reacción abre el chat y la marca como leída.
    await tester.tap(find.textContaining('a tu mensaje'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    final reaction = await b.db
        .doc('notifications/u1/items/reaction_m1_u2')
        .get();
    expect(reaction.data()!['read'], isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Contacto nuevo → perfil de quien te agregó.
    await tester.tap(find.textContaining('te agregó a sus contactos'));
    await tester.pumpAndSettle();
    expect(find.byType(UserProfileScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Todo leído: desaparece el botón.
    await b.db.doc('notifications/u1/items/contact_added_u3').update({
      'read': false,
    });
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Marcar todo como leído'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Marcar todo como leído'), findsNothing);
    expect(find.text('NUEVAS'), findsNothing);

    // Deslizar elimina.
    await tester.drag(
      find.textContaining('te añadió a «Equipo»'),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(
      (await b.db.doc('notifications/u1/items/group_added_g1').get()).exists,
      isFalse,
    );
  });

  testWidgets('ajustes: interruptores de notificaciones', (tester) async {
    final b = await seededBackend();
    await launch(tester, b);
    await tester.tap(find.text('Perfil').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Mostrar vista previa'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Grupos y canales'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mostrar vista previa'));
    await tester.pumpAndSettle();
    final doc = (await b.db.doc('users/u1/private/settings').get()).data()!;
    expect(doc['notifications'], {
      'messages': true,
      'groups': false,
      'activity': true,
      'preview': false,
    });
    expect(find.text('Solo "Nuevo mensaje"'), findsOneWidget);
  });
}
