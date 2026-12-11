import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/core/utils/date_labels.dart';
import 'package:zync/features/chats/application/attachment_picker.dart';
import 'package:zync/features/chats/application/chat_controller.dart';
import 'package:zync/features/chats/application/chat_providers.dart';
import 'package:zync/features/chats/application/delivery_receipts.dart';
import 'package:zync/features/chats/domain/chat.dart';
import 'package:zync/features/chats/domain/message.dart';

import '../../fakes.dart';

Chat chat(
  String id, {
  String? lastFrom = 'u2',
  DateTime? at,
  Map<String, MemberState> state = const {},
  Map<String, int> unread = const {},
  ChatType type = ChatType.direct,
}) => Chat(
  id: id,
  type: type,
  members: const ['u1', 'u2'],
  lastMessage: lastFrom == null
      ? null
      : LastMessage(
          id: 'm-$id',
          senderId: lastFrom,
          type: MessageType.text,
          preview: 'x',
        ),
  lastMessageAt: at ?? DateTime(2026, 1, 1),
  memberState: state,
  unreadCounts: unread,
);

void main() {
  group('DateLabels', () {
    final now = DateTime(2026, 12, 10, 18, 30); // jueves

    test('lista de chats', () {
      expect(
        DateLabels.chatListTime(DateTime(2026, 12, 10, 9, 5), now),
        '09:05',
      );
      expect(DateLabels.chatListTime(DateTime(2026, 12, 9, 23), now), 'Ayer');
      expect(DateLabels.chatListTime(DateTime(2026, 12, 7), now), 'lunes');
      expect(DateLabels.chatListTime(DateTime(2026, 11, 3), now), '03/11/26');
    });

    test('separadores y última conexión', () {
      expect(DateLabels.daySeparator(DateTime(2026, 12, 10), now), 'Hoy');
      expect(DateLabels.daySeparator(DateTime(2026, 12, 8), now), 'Martes');
      expect(
        DateLabels.daySeparator(DateTime(2026, 3, 12), now),
        '12 de marzo',
      );
      expect(
        DateLabels.daySeparator(DateTime(2025, 3, 12), now),
        '12 de marzo de 2025',
      );
      expect(
        DateLabels.lastSeen(DateTime(2026, 12, 9, 7, 4), now),
        'últ. vez ayer a las 07:04',
      );
    });

    test('tamaños', () {
      expect(formatBytes(900), '900 B');
      expect(formatBytes(1536), '1,5 KB');
      expect(formatBytes(15 * 1024 * 1024), '15 MB');
    });
  });

  test('mimeTypeFor', () {
    expect(mimeTypeFor('Foto.JPG'), 'image/jpeg');
    expect(mimeTypeFor('informe.pdf'), 'application/pdf');
    expect(mimeTypeFor('sin_extension'), 'application/octet-stream');
  });

  test(
    'lista: fijados primero, archivados aparte y directos vacíos ocultos',
    () {
      final data = buildChatList(
        [
          chat('a', at: DateTime(2026, 1, 3)),
          chat('b', at: DateTime(2026, 1, 2)),
          chat('c', at: DateTime(2026, 1, 4)),
          chat('vacio', lastFrom: null, at: DateTime(2026, 1, 9)),
          chat(
            'grupo',
            lastFrom: null,
            type: ChatType.group,
            at: DateTime(2026, 1, 1),
          ),
        ],
        {
          'b': ChatSettings(pinned: true, pinnedAt: DateTime(2026, 1, 1)),
          'c': const ChatSettings(archived: true),
        },
      );
      expect(data.active.map((e) => e.chat.id), ['b', 'a', 'grupo']);
      expect(data.archived.map((e) => e.chat.id), ['c']);
    },
  );

  test('confirmación de entrega solo para mensajes ajenos sin marcar', () {
    final at = DateTime(2026, 1, 1, 10);
    expect(needsDeliveryMark(chat('a', at: at), 'u1'), isTrue);
    expect(needsDeliveryMark(chat('a', at: at, lastFrom: 'u1'), 'u1'), isFalse);
    expect(
      needsDeliveryMark(
        chat(
          'a',
          at: at,
          state: {'u1': MemberState(deliveredAt: at)},
        ),
        'u1',
      ),
      isFalse,
    );
    expect(
      needsDeliveryMark(
        chat(
          'a',
          at: at,
          state: {
            'u1': MemberState(
              deliveredAt: at.subtract(const Duration(minutes: 1)),
            ),
          },
        ),
        'u1',
      ),
      isTrue,
    );
  });

  group('ChatController', () {
    test('"escribiendo" se renueva cada 4 s y se borra al vaciar el texto o enviar', () async {
      final backend = await TestBackend.signedInWithProfile();
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      await c.read(chatRepositoryProvider).openDirectChat('u1', 'u2');
      const id = 'direct_u1_u2';
      final sub = c.listen(chatControllerProvider(id), (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(chatControllerProvider(id).notifier);
      final t0 = DateTime(2026);
      final writes = backend.typing.writes;

      ctrl.onTextChanged('h', now: t0);
      await pumpEventQueue();
      expect(writes, ['$id:u1:true']);

      ctrl.onTextChanged('ho', now: t0.add(const Duration(seconds: 1)));
      await pumpEventQueue();
      expect(writes, hasLength(1), reason: 'no repite escrituras');

      ctrl.onTextChanged('hol', now: t0.add(const Duration(seconds: 5)));
      await pumpEventQueue();
      expect(writes, hasLength(2), reason: 'renueva a los 4 s');

      ctrl.onTextChanged('', now: t0.add(const Duration(seconds: 6)));
      await pumpEventQueue();
      expect(writes.last, '$id:u1:false');
      expect(backend.typing.of(id), isEmpty);

      ctrl.onTextChanged('otra', now: t0.add(const Duration(seconds: 7)));
      await ctrl.sendText('otra');
      expect(writes.last, '$id:u1:false', reason: 'enviar borra la marca');
    });

    test('responder, editar y adjuntar', () async {
      final backend = await TestBackend.signedInWithProfile();
      await backend.db.doc('users/u2').set({
        'username': 'beto',
        'displayName': 'Beto',
      });
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      await c.read(chatRepositoryProvider).openDirectChat('u1', 'u2');
      const id = 'direct_u1_u2';
      final sub = c.listen(chatControllerProvider(id), (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(chatControllerProvider(id).notifier);
      final repo = c.read(messageRepositoryProvider);

      final firstId = (await repo.send(
        'u2',
        const OutgoingMessage(
          chatId: id,
          type: MessageType.text,
          text: 'Hola Ana',
        ),
      )).valueOrNull!;
      final first = (await repo.watchMessage(id, firstId).first)!;

      ctrl.startReply(first);
      expect(await ctrl.sendText('¡Hola!'), isA<Ok<void>>());
      expect(c.read(chatControllerProvider(id)).replyTo, isNull);
      var mine = (await repo.watchMessages(id).first).first;
      expect(mine.replyTo!.messageId, firstId);
      expect(mine.replyTo!.preview, 'Hola Ana');

      ctrl.startEdit(mine);
      await ctrl.sendText('¡Hola, Beto!');
      mine = (await repo.watchMessage(id, mine.id).first)!;
      expect(mine.text, '¡Hola, Beto!');
      expect(mine.isEdited, isTrue);

      final tooLong = await ctrl.sendText('x' * 4001);
      expect(tooLong, isA<Err<void>>());

      final tmp = File('${Directory.systemTemp.path}/zync_doc.pdf')
        ..writeAsStringSync('pdf');
      addTearDown(tmp.deleteSync);
      final sent = await ctrl.sendAttachment(
        PickedAttachment(
          file: tmp,
          name: 'informe.pdf',
          sizeBytes: 3,
          mimeType: 'application/pdf',
        ),
      );
      expect(sent, isA<Ok<void>>());
      expect(
        backend.media.uploads.single,
        matches(RegExp(r'^chats/direct_u1_u2/files/.+\.pdf$')),
      );
      final file = (await repo.watchMessages(id).first).first;
      expect(file.type, MessageType.file);
      expect(file.attachment!.name, 'informe.pdf');
      expect(c.read(chatControllerProvider(id)).uploads, isEmpty);

      final huge = await ctrl.sendAttachment(
        PickedAttachment(
          file: tmp,
          name: 'big.zip',
          sizeBytes: 60 * 1024 * 1024,
          mimeType: 'application/zip',
        ),
      );
      expect(huge, isA<Err<void>>());
    });

    test('marca leído una sola vez por estado', () async {
      final backend = await TestBackend.signedInWithProfile();
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      final sub = c.listen(chatControllerProvider('x'), (_, _) {});
      addTearDown(sub.close);
      await backend.db.doc('chats/x').set({
        'members': ['u1', 'u2'],
        'unread': {'u1': 2},
      });
      final ctrl = c.read(chatControllerProvider('x').notifier);
      final unreadChat = chat('x', unread: {'u1': 2});

      ctrl.markReadIfNeeded(unreadChat);
      await pumpEventQueue();
      expect((await backend.db.doc('chats/x').get()).data()!['unread'], {
        'u1': 0,
      });

      await backend.db.doc('chats/x').update({'unread.u1': 7});
      ctrl.markReadIfNeeded(unreadChat); // mismo estado: no se repite
      await pumpEventQueue();
      expect((await backend.db.doc('chats/x').get()).data()!['unread'], {
        'u1': 7,
      });

      ctrl.markReadIfNeeded(chat('x', lastFrom: 'u1'));
      await pumpEventQueue();
      expect((await backend.db.doc('chats/x').get()).data()!['unread'], {
        'u1': 7,
      }, reason: 'nada nuevo de otros');
    });
  });
}
