import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/features/chats/data/chat_mapper.dart';
import 'package:zync/features/chats/data/firestore_group_repository.dart';
import 'package:zync/features/chats/data/message_mapper.dart';
import 'package:zync/features/chats/domain/chat.dart';
import 'package:zync/features/chats/domain/group_repository.dart';
import 'package:zync/features/chats/domain/message.dart';

import '../../fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FakeMediaRepository media;
  late FirestoreGroupRepository groups;

  setUp(() {
    db = FakeFirebaseFirestore();
    media = FakeMediaRepository();
    groups = FirestoreGroupRepository(db, media);
  });

  Future<Chat> load(String id) async =>
      ChatMapper.fromFirestore(id, (await db.doc('chats/$id').get()).data()!);

  test('crea un grupo con el creador como administrador', () async {
    final id = (await groups.create(
      'u1',
      const NewGroup(
        type: ChatType.group,
        title: '  Equipo   de diseño ',
        memberIds: ['u2', 'u3', 'u2'],
      ),
    )).valueOrNull!;
    final data = (await db.doc('chats/$id').get()).data()!;
    expect(data['title'], 'Equipo de diseño');
    expect(data['members'], ['u1', 'u2', 'u3']);
    expect(data['admins'], ['u1']);
    expect(data['updatedBy'], 'u1');
    expect(data['isPublic'], isFalse);
    expect(data['searchKeys'], isEmpty);
    expect(data['lastMessage'], isNull);
  });

  test('valida nombre y miembros', () async {
    expect(
      await groups.create(
        'u1',
        const NewGroup(type: ChatType.group, title: ' ', memberIds: ['u2']),
      ),
      isA<Err<String>>(),
    );
    expect(
      await groups.create(
        'u1',
        const NewGroup(type: ChatType.group, title: 'Solo'),
      ),
      isA<Err<String>>(),
    );
  });

  test('canal público con foto y claves de búsqueda', () async {
    final id = (await groups.create(
      'u1',
      NewGroup(
        type: ChatType.channel,
        title: 'Noticias Tech',
        isPublic: true,
        photo: tempFile('foto.png'),
      ),
    )).valueOrNull!;
    final chat = await load(id);
    expect(chat.isPublic, isTrue);
    expect(chat.members, ['u1']);
    expect(chat.photoUrl, contains('groups%2F$id%2Fphoto'));
    expect(media.uploads.single, startsWith('groups/$id/photo/'));
    final keys = (await db.doc('chats/$id').get()).data()!['searchKeys'];
    expect(keys, containsAll(['n', 'noticias', 'tech']));

    final found = (await groups.searchPublicChannels('tech not')).valueOrNull!;
    expect(found.single.id, id);
    expect((await groups.searchPublicChannels('deportes')).valueOrNull, []);
  });

  test('miembros, administradores y salida del único administrador', () async {
    final id = (await groups.create(
      'u1',
      const NewGroup(type: ChatType.group, title: 'G', memberIds: ['u2']),
    )).valueOrNull!;
    var chat = await load(id);

    await groups.addMembers('u1', chat, ['u3', 'u2']);
    chat = await load(id);
    expect(chat.members, ['u1', 'u2', 'u3']);

    // Un miembro que no es administrador no gestiona.
    expect(await groups.addMembers('u2', chat, ['u4']), isA<Err<void>>());

    await groups.setAdmin('u1', chat, 'u2', admin: true);
    chat = await load(id);
    expect(chat.admins, ['u1', 'u2']);
    await groups.setAdmin('u1', chat, 'u2', admin: false);
    chat = await load(id);
    expect(
      await groups.setAdmin('u1', chat, 'u1', admin: false),
      isA<Err<void>>(),
      reason: 'debe quedar al menos un administrador',
    );

    await groups.removeMember('u1', chat, 'u3');
    chat = await load(id);
    expect(chat.members, ['u1', 'u2']);

    await groups.leave('u1', chat);
    chat = await load(id);
    expect(chat.members, ['u2']);
    expect(chat.admins, ['u2'], reason: 'cede la administración');
    expect((await db.doc('chats/$id').get()).data()!['updatedBy'], 'u1');
  });

  test('unirse solo a canales públicos', () async {
    final pub = (await groups.create(
      'u1',
      const NewGroup(type: ChatType.channel, title: 'P', isPublic: true),
    )).valueOrNull!;
    final priv = (await groups.create(
      'u1',
      const NewGroup(type: ChatType.channel, title: 'Q'),
    )).valueOrNull!;
    expect(await groups.join('u2', await load(pub)), isA<Ok<void>>());
    expect((await load(pub)).members, ['u1', 'u2']);
    expect(await groups.join('u2', await load(priv)), isA<Err<void>>());
  });

  test('editar información', () async {
    final id = (await groups.create(
      'u1',
      const NewGroup(type: ChatType.channel, title: 'Viejo'),
    )).valueOrNull!;
    await groups.updateInfo(
      'u1',
      await load(id),
      title: 'Nuevo',
      description: 'Desc',
      isPublic: true,
    );
    final chat = await load(id);
    expect(chat.title, 'Nuevo');
    expect(chat.description, 'Desc');
    expect(chat.isPublic, isTrue);
    expect(await groups.updateInfo('u2', chat, title: 'X'), isA<Err<void>>());
  });

  group('avisos de sistema', () {
    String name(String uid) =>
        {'u1': 'Tú', 'u2': 'Beto', 'u3': 'Carla', 'u4': 'Dani'}[uid]!;

    test('redacción en tercera y segunda persona', () {
      String d(
        SystemAction a,
        String actor, {
        List<String> targets = const [],
        String? title,
        bool channel = false,
      }) => describeSystemEvent(
        SystemEvent(action: a, targets: targets, title: title),
        actor,
        name,
        channel: channel,
        myUid: 'u1',
      );
      expect(
        d(SystemAction.created, 'u1', title: 'Equipo'),
        'Creaste el grupo «Equipo»',
      );
      expect(
        d(SystemAction.created, 'u2', channel: true),
        'Beto creó el canal',
      );
      expect(
        d(SystemAction.added, 'u1', targets: ['u2', 'u3', 'u4']),
        'Añadiste a Beto, Carla y Dani',
      );
      expect(d(SystemAction.added, 'u2', targets: ['u1']), 'Beto te añadió');
      expect(
        d(SystemAction.added, 'u2', targets: ['u3', 'u1']),
        'Beto añadió a Carla y a ti',
      );
      expect(
        d(SystemAction.removed, 'u2', targets: ['u3']),
        'Beto eliminó a Carla',
      );
      expect(d(SystemAction.left, 'u3'), 'Carla salió');
      expect(d(SystemAction.joined, 'u1'), 'Te uniste');
      expect(
        d(SystemAction.promoted, 'u2', targets: ['u3', 'u4']),
        'Beto nombró administradores a Carla y Dani',
      );
      expect(
        d(SystemAction.promoted, 'u2', targets: ['u1']),
        'Beto te nombró administrador',
      );
      expect(
        d(SystemAction.renamed, 'u1', title: 'X'),
        'Cambiaste el nombre a «X»',
      );
    });

    test('se leen del documento y del último mensaje', () {
      final m = MessageMapper.fromFirestore('m1', 'c', {
        'senderId': 'u1',
        'type': 'system',
        'system': {
          'action': 'removed',
          'targets': ['u2'],
        },
      });
      expect(m.type, MessageType.system);
      expect(m.system?.action, SystemAction.removed);
      expect(m.system?.targets, ['u2']);
      expect(
        MessageMapper.fromFirestore('m2', 'c', {
          'type': 'system',
          'system': {'action': 'desconocida'},
        }).system,
        isNull,
      );
      final chat = ChatMapper.fromFirestore('c', {
        'type': 'group',
        'lastMessage': {
          'id': 'm1',
          'senderId': 'u1',
          'type': 'system',
          'preview': 'Ana salió',
          'system': {'action': 'left'},
        },
      });
      expect(chat.lastMessage?.system?.action, SystemAction.left);
    });
  });
}
