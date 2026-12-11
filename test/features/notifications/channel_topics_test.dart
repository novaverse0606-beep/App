import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/features/chats/domain/chat.dart';
import 'package:zync/features/notifications/application/channel_topics.dart';
import 'package:zync/features/notifications/application/notification_providers.dart';
import 'package:zync/features/notifications/domain/notification_settings.dart';

import '../../fakes.dart';

Chat channel(String id, {bool public = true, List<String>? members}) => Chat(
  id: id,
  type: ChatType.channel,
  members: members ?? const ['u1', 'u2'],
  isPublic: public,
);

Map<String, Object?> channelDoc({required bool public}) => {
  'type': 'channel',
  'members': ['u1', 'u2'],
  'admins': ['u2'],
  'title': 'Canal',
  'createdBy': 'u2',
  'createdAt': Timestamp.fromDate(DateTime(2026)),
  'lastMessage': null,
  'lastMessageAt': Timestamp.fromDate(DateTime(2026)),
  'memberState': <String, Object?>{},
  'unread': <String, Object?>{},
  'pinnedMessageIds': <String>[],
  'isPublic': public,
};

void main() {
  final now = DateTime(2026, 12, 10, 12);

  group('ChannelTopics.desired', () {
    test('solo canales públicos de los que es miembro', () {
      final topics = ChannelTopics.desired(
        uid: 'u1',
        chats: [
          channel('pub'),
          channel('priv', public: false),
          channel('ajeno', members: const ['u2']),
          const Chat(id: 'g', type: ChatType.group, members: ['u1']),
        ],
        settings: const {},
        prefs: NotificationSettings.defaults,
        now: now,
      );
      expect(topics, {'ch_pub_p'});
    });

    test('sin vista previa usa el otro tema; sin grupos, ninguno', () {
      Set<String> with_(NotificationSettings prefs) => ChannelTopics.desired(
        uid: 'u1',
        chats: [channel('pub')],
        settings: const {},
        prefs: prefs,
        now: now,
      );
      expect(with_(const NotificationSettings(preview: false)), {'ch_pub_n'});
      expect(with_(const NotificationSettings(groups: false)), isEmpty);
    });

    test('silenciado: sin tema hasta que caduca', () {
      final until = now.add(const Duration(hours: 1));
      final settings = {'pub': ChatSettings(muted: true, mutedUntil: until)};
      expect(
        ChannelTopics.desired(
          uid: 'u1',
          chats: [channel('pub')],
          settings: settings,
          prefs: NotificationSettings.defaults,
          now: now,
        ),
        isEmpty,
      );
      expect(ChannelTopics.nextUnmute([channel('pub')], settings, now), until);
      expect(
        ChannelTopics.desired(
          uid: 'u1',
          chats: [channel('pub')],
          settings: settings,
          prefs: NotificationSettings.defaults,
          now: until.add(const Duration(seconds: 1)),
        ),
        {'ch_pub_p'},
      );
    });
  });

  group('ChannelTopicSync', () {
    test('suscribe y da de baja solo la diferencia', () async {
      final push = FakePushMessaging();
      final store = FakeTopicStore()..saved = {'ch_viejo_p', 'ch_a_p'};
      final sync = ChannelTopicSync(push, store);
      await sync.sync({'ch_a_p', 'ch_b_n'});
      expect(push.calls, ['unsubscribe:ch_viejo_p', 'subscribe:ch_b_n']);
      expect(store.saved, {'ch_a_p', 'ch_b_n'});

      await sync.clear();
      expect(store.saved, isEmpty);
    });
  });

  test(
    'observador: sigue los canales, la vista previa y el cierre de sesión',
    () async {
      final backend = await TestBackend.signedInWithProfile();
      await backend.db.doc('chats/pub').set(channelDoc(public: true));
      await backend.db.doc('chats/priv').set(channelDoc(public: false));
      final c = await backend.readyContainer();
      addTearDown(c.dispose);
      c.listen(channelTopicObserverProvider, (_, _) {});
      Future<void> settle() async {
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      await settle();
      expect(backend.push.topics, {'ch_pub_p'});

      await backend.db.doc('users/u1/private/settings').set({
        'notifications': {'preview': false},
      }, SetOptions(merge: true));
      await settle();
      expect(backend.push.topics, {'ch_pub_n'});

      await backend.db.doc('users/u1/chatSettings/pub').set({
        'muted': true,
        'mutedUntil': null,
      });
      await settle();
      expect(backend.push.topics, isEmpty);

      await backend.db.doc('users/u1/chatSettings/pub').delete();
      await settle();
      expect(backend.push.topics, {'ch_pub_n'});

      await c.read(deviceRegistrarProvider).unregister('u1');
      expect(backend.push.topics, isEmpty);
      expect(backend.topicStore.saved, isEmpty);
      expect(backend.push.calls.last, 'unregister');
    },
  );
}
