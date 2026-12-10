import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/features/chats/data/firestore_chat_repository.dart';
import 'package:zync/features/chats/data/firestore_message_repository.dart';
import 'package:zync/features/chats/domain/chat.dart';
import 'package:zync/features/chats/domain/message.dart';

import '../../fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FakeMediaRepository media;
  late FirestoreChatRepository chats;
  late FirestoreMessageRepository messages;

  setUp(() async {
    db = FakeFirebaseFirestore();
    media = FakeMediaRepository();
    chats = FirestoreChatRepository(db);
    messages = FirestoreMessageRepository(db, media);
    for (final u in ['u1', 'u2', 'u3']) {
      await db.doc('users/$u').set({'username': u, 'displayName': u});
    }
  });

  Future<String> direct() async =>
      (await chats.openDirectChat('u2', 'u1')).valueOrNull!;

  group('ChatRepository', () {
    test('abre el chat directo con id determinista y no lo duplica', () async {
      final id = await direct();
      expect(id, 'direct_u1_u2');
      final data = (await db.doc('chats/$id').get()).data()!;
      expect(data['members'], ['u1', 'u2']);
      expect(data['type'], 'direct');
      expect(data['lastMessage'], isNull);

      await db.doc('chats/$id').update({'title': 'marca'});
      expect(await chats.openDirectChat('u1', 'u2'), isA<Ok<String>>());
      expect((await db.doc('chats/$id').get()).data()!['title'], 'marca');
    });

    test('no permite chatear consigo mismo', () async {
      expect(await chats.openDirectChat('u1', 'u1'), isA<Err<String>>());
    });

    test(
      'marca leído, entregado y escribiendo solo para el propio usuario',
      () async {
        final id = await direct();
        await db.doc('chats/$id').update({'unread.u1': 3});
        await chats.markRead(id, 'u1');
        await chats.setTyping(id, 'u1', typing: true);
        var chat = (await chats.watchChat(id).first)!;
        expect(chat.unreadFor('u1'), 0);
        expect(chat.memberState['u1']?.readAt, isNotNull);
        expect(chat.typing.keys, ['u1']);

        await chats.setTyping(id, 'u1', typing: false);
        await chats.markDelivered(id, 'u2');
        chat = (await chats.watchChat(id).first)!;
        expect(chat.typing, isEmpty);
        expect(chat.memberState['u2']?.deliveredAt, isNotNull);
      },
    );

    test('guarda ajustes privados por chat', () async {
      await chats.updateChatSettings(
        'u1',
        'c1',
        const ChatSettings(muted: true, archived: true),
      );
      final settings = await chats.watchChatSettings('u1').first;
      expect(settings['c1']!.muted, isTrue);
      expect(settings['c1']!.archived, isTrue);
      expect(settings['c1']!.isMutedAt(DateTime.now()), isTrue);
    });
  });

  group('MessageRepository', () {
    test('envía, actualiza el último mensaje y limpia "escribiendo"', () async {
      final id = await direct();
      await chats.setTyping(id, 'u1', typing: true);
      final sent = await messages.send(
        'u1',
        OutgoingMessage(
          chatId: id,
          type: MessageType.text,
          text: '  Hola, ¿qué tal?  ',
        ),
      );
      final messageId = sent.valueOrNull!;

      final doc = (await db.doc('chats/$id/messages/$messageId').get()).data()!;
      expect(doc['text'], 'Hola, ¿qué tal?');
      expect(doc['keywords'], ['hola', 'que', 'tal']);
      expect(doc['enc'], 'none');

      final chat = (await chats.watchChat(id).first)!;
      expect(chat.lastMessage!.id, messageId);
      expect(chat.lastMessage!.preview, 'Hola, ¿qué tal?');
      expect(chat.lastMessage!.senderId, 'u1');
      expect(chat.typing, isEmpty);
      expect(chat.memberState['u1']?.readAt, isNotNull);

      final list = await messages.watchMessages(id).first;
      expect(list.single.text, 'Hola, ¿qué tal?');
    });

    test('edita, reacciona, elimina para mí y para todos', () async {
      final id = await direct();
      final m = (await messages.send(
        'u1',
        OutgoingMessage(chatId: id, type: MessageType.text, text: 'hola'),
      )).valueOrNull!;

      await messages.edit(id, m, 'hola editado');
      await messages.react(id, m, 'u2', '❤️');
      var msg = (await messages.watchMessage(id, m).first)!;
      expect(msg.text, 'hola editado');
      expect(msg.isEdited, isTrue);
      expect(msg.reactions, {'u2': '❤️'});

      await messages.react(id, m, 'u2', null);
      await messages.deleteForMe(id, m, 'u2');
      msg = (await messages.watchMessage(id, m).first)!;
      expect(msg.reactions, isEmpty);
      expect(msg.isVisibleTo('u2'), isFalse);
      expect(msg.isVisibleTo('u1'), isTrue);

      await messages.deleteForEveryone(id, m);
      msg = (await messages.watchMessage(id, m).first)!;
      expect(msg.deletedForAll, isTrue);
      expect(msg.text, isNull);
      expect(msg.preview, 'Mensaje eliminado');
    });

    test('reenvía copiando el adjunto a la carpeta del chat destino', () async {
      final id = await direct();
      final group = 'g1';
      await db.doc('chats/$group').set({
        'type': 'group',
        'members': ['u1', 'u3'],
      });
      final original = Message(
        id: 'm1',
        chatId: id,
        senderId: 'u2',
        type: MessageType.image,
        text: 'foto',
        attachment: MessageAttachment(
          url: 'https://x',
          storagePath: 'chats/$id/images/a.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: 10,
          width: 4,
          height: 3,
        ),
      );
      final result = await messages.forward('u1', original, [group]);
      expect(result, isA<Ok<void>>());
      expect(
        media.copies.single,
        startsWith('chats/$id/images/a.jpg -> chats/g1/images/fwd_'),
      );

      final fwd = (await messages.watchMessages(group).first).single;
      expect(fwd.forwardedFrom!.messageId, 'm1');
      expect(fwd.forwardedFrom!.senderId, 'u2');
      expect(fwd.attachment!.storagePath, startsWith('chats/g1/images/'));
      expect(fwd.attachment!.width, 4);
      expect(fwd.text, 'foto');
    });

    test('destacados y búsqueda por palabras completas', () async {
      final id = await direct();
      Future<String> send(String text) async => (await messages.send(
        'u1',
        OutgoingMessage(chatId: id, type: MessageType.text, text: text),
      )).valueOrNull!;
      final a = await send('Nos vemos mañana en la estación');
      await send('Mañana no puedo');
      await send('otra cosa');

      final found = (await messages.search(id, 'mañana estación')).valueOrNull!;
      expect(found.map((m) => m.id), [a]);
      expect((await messages.search(id, 'MANANA')).valueOrNull, hasLength(2));
      expect((await messages.search(id, 'x')).valueOrNull, isEmpty);

      final msg = (await messages.watchMessage(id, a).first)!;
      await messages.setStarred('u1', msg, starred: true);
      expect(await messages.watchStarredIds('u1').first, {a});
      final starred = (await messages.starredMessages('u1')).valueOrNull!;
      expect(starred.single.message.text, 'Nos vemos mañana en la estación');

      await messages.setStarred('u1', msg, starred: false);
      expect(await messages.watchStarredIds('u1').first, isEmpty);
    });
  });
}
