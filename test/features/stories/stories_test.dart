import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/features/stories/application/story_providers.dart';
import 'package:zync/features/stories/data/firestore_story_repository.dart';
import 'package:zync/features/stories/domain/story.dart';

import '../../fakes.dart';

Story story(
  String id,
  String author,
  DateTime at, {
  Duration life = Story.lifetime,
}) => Story(
  id: id,
  authorId: author,
  type: StoryType.text,
  text: id,
  createdAt: at,
  expiresAt: at.add(life),
);

void main() {
  final now = DateTime(2026, 12, 10, 12);

  group('groupStories', () {
    test('agrupa por autor, ordena y descarta caducadas', () {
      final groups = groupStories(
        [
          story('a2', 'ana', now.subtract(const Duration(hours: 1))),
          story('a1', 'ana', now.subtract(const Duration(hours: 3))),
          story('b1', 'beto', now.subtract(const Duration(minutes: 5))),
          story(
            'c1',
            'carla',
            now.subtract(const Duration(hours: 25)),
          ), // caducada
        ],
        now: now,
        seen: {'b1'},
      );
      expect(groups.map((g) => g.authorId), ['ana', 'beto']);
      expect(groups.first.stories.map((s) => s.id), ['a1', 'a2']);
      expect(groups.last.allSeen({'b1'}), isTrue);
      expect(groups.first.firstUnseenIndex({'a1'}), 1);
      expect(groups.first.firstUnseenIndex({'a1', 'a2'}), 0);
    });

    test('sin ver primero, luego por recientes', () {
      final groups = groupStories(
        [
          story('a', 'ana', now.subtract(const Duration(minutes: 1))),
          story('b', 'beto', now.subtract(const Duration(hours: 2))),
        ],
        now: now,
        seen: {'a'},
      );
      expect(groups.map((g) => g.authorId), ['beto', 'ana']);
    });
  });

  group('FirestoreStoryRepository', () {
    late TestBackend backend;
    late FirestoreStoryRepository repo;

    setUp(() async {
      backend = await TestBackend.signedInWithProfile();
      repo = FirestoreStoryRepository(
        backend.db,
        backend.media,
        clock: () => backend.clock.now,
      );
    });

    test('publica texto para sus contactos (sin el autor)', () async {
      final id = (await repo.publish(
        'u1',
        const TextStoryDraft(text: ' Hola ', backgroundColor: 0xFFB7FF00),
        viewerIds: ['u2', 'u1', 'u2'],
      )).valueOrNull!;
      final data = (await backend.db.doc('stories/$id').get()).data()!;
      expect(data['text'], 'Hola');
      expect(data['viewerIds'], ['u2']);
      expect(data['audience'], 'contacts');
      expect(
        (data['expiresAt'] as Timestamp).toDate(),
        backend.clock.now.add(Story.lifetime),
      );
      expect(
        await repo.publish(
          'u1',
          const TextStoryDraft(text: '  ', backgroundColor: 0),
          viewerIds: const [],
        ),
        isA<Err<String>>(),
      );
    });

    test('publica foto con pie y la borra con su archivo', () async {
      final id = (await repo.publish(
        'u1',
        ImageStoryDraft(
          image: tempFile('s.jpg'),
          caption: 'Atardecer',
          audience: StoryAudience.everyone,
        ),
        viewerIds: const ['u2'],
      )).valueOrNull!;
      final data = (await backend.db.doc('stories/$id').get()).data()!;
      expect(data['type'], 'image');
      expect(data['mediaPath'], startsWith('stories/u1/$id.'));
      expect(data['text'], 'Atardecer');
      expect(backend.media.uploads.single, data['mediaPath']);

      final own = await repo.watchOwn('u1', backend.clock.now).first;
      expect(await repo.delete(own.single), isA<Ok<void>>());
      expect((await backend.db.doc('stories/$id').get()).exists, isFalse);
      expect(backend.media.deletes, [data['mediaPath']]);
    });

    test('feed, propias y públicas excluyen caducadas', () async {
      final db = backend.db;
      final t = backend.clock.now;
      Future<void> add(String id, Map<String, Object?> extra) =>
          db.doc('stories/$id').set({
            'type': 'text',
            'text': id,
            'audience': 'contacts',
            'viewerIds': ['u1'],
            'createdAt': Timestamp.fromDate(t),
            'expiresAt': Timestamp.fromDate(t.add(const Duration(hours: 1))),
            ...extra,
          });
      await add('vigente', {'authorId': 'u2'});
      await add('caducada', {
        'authorId': 'u2',
        'expiresAt': Timestamp.fromDate(t.subtract(const Duration(minutes: 1))),
      });
      await add('ajena', {'authorId': 'u3', 'viewerIds': <String>[]});
      await add('publica', {
        'authorId': 'u3',
        'audience': 'everyone',
        'viewerIds': <String>[],
      });
      expect((await repo.watchFeed('u1', t).first).map((s) => s.id), [
        'vigente',
      ]);
      expect((await repo.watchPublicBy('u3', t).first).map((s) => s.id), [
        'publica',
      ]);
      expect(await repo.watchOwn('u1', t).first, isEmpty);
    });

    test('visualizaciones y reacciones', () async {
      expect((await repo.hasViewed('s1', 'u2')).valueOrNull, isFalse);
      await repo.markViewed('s1', 'u2');
      await repo.react('s1', 'u3', '🔥');
      await repo.markViewed('s1', 'u3'); // no borra la reacción
      expect((await repo.hasViewed('s1', 'u2')).valueOrNull, isTrue);
      final views = await repo.watchViewers('s1').first;
      expect(views.map((v) => v.viewerId), unorderedEquals(['u2', 'u3']));
      expect(views.firstWhere((v) => v.viewerId == 'u3').reaction, '🔥');
    });
  });

  group('StoryController', () {
    test('publica para los contactos y responde por chat directo', () async {
      final backend = await TestBackend.signedInWithProfile();
      final db = backend.db;
      await db.doc('users/u2').set({'username': 'beto', 'displayName': 'B'});
      await db.doc('users/u1/contacts/u2').set({'addedAt': Timestamp.now()});
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      final controller = c.read(storyControllerProvider.notifier);

      final id = (await controller.publish(
        const TextStoryDraft(text: 'Hola', backgroundColor: 0),
      )).valueOrNull!;
      expect((await db.doc('stories/$id').get()).data()!['viewerIds'], ['u2']);

      final theirs = Story(
        id: 'sb',
        authorId: 'u2',
        type: StoryType.image,
        expiresAt: backend.clock.now.add(const Duration(hours: 1)),
      );
      final chatId = (await controller.reply(
        theirs,
        '¡Qué bien!',
      )).valueOrNull!;
      expect(chatId, 'direct_u1_u2');
      final msg = (await db.collection('chats/$chatId/messages').get())
          .docs
          .single
          .data();
      expect(msg['text'], '¡Qué bien!');
      expect((msg['replyTo'] as Map)['storyId'], 'sb');
      expect((msg['replyTo'] as Map)['preview'], '📷 Historia');

      await controller.react(theirs, '❤️');
      expect(
        (await db.doc('stories/sb/viewers/u1').get()).data()!['reaction'],
        '❤️',
      );
      expect(c.read(seenStoriesProvider), contains('sb'));
    });

    test('marca vistas solo historias ajenas y una vez', () async {
      final backend = await TestBackend.signedInWithProfile();
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      final controller = c.read(storyControllerProvider.notifier);
      final exp = backend.clock.now.add(const Duration(hours: 1));
      await controller.markViewed(
        Story(id: 'mia', authorId: 'u1', type: StoryType.text, expiresAt: exp),
      );
      expect(
        (await backend.db.doc('stories/mia/viewers/u1').get()).exists,
        isFalse,
      );
      await controller.markViewed(
        Story(id: 'suya', authorId: 'u2', type: StoryType.text, expiresAt: exp),
      );
      expect(
        (await backend.db.doc('stories/suya/viewers/u1').get()).exists,
        isTrue,
      );
      expect(c.read(seenStoriesProvider), {'suya'});
    });

    test('SeenStories consulta las ya vistas del feed', () async {
      final backend = await TestBackend.signedInWithProfile();
      final db = backend.db;
      final t = backend.clock.now;
      for (final id in ['s1', 's2']) {
        await db.doc('stories/$id').set({
          'authorId': 'u2',
          'type': 'text',
          'text': id,
          'viewerIds': ['u1'],
          'createdAt': Timestamp.fromDate(t),
          'expiresAt': Timestamp.fromDate(t.add(const Duration(hours: 1))),
        });
      }
      await db.doc('stories/s1/viewers/u1').set({'viewedAt': Timestamp.now()});
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      c.listen(storyFeedProvider, (_, _) {});
      for (
        var i = 0;
        i < 100 &&
            (c.read(seenStoriesProvider).isEmpty ||
                c.read(storyFeedProvider).value == null);
        i++
      ) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(c.read(seenStoriesProvider), {'s1'});
      final feed = c.read(storyFeedProvider).value!;
      expect(
        feed.others.single.firstUnseenIndex(c.read(seenStoriesProvider)),
        1,
      );
    });
  });
}
