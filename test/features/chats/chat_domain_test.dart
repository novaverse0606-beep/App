import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/features/chats/data/chat_mapper.dart';
import 'package:zync/features/chats/data/realtime_typing_repository.dart';
import 'package:zync/features/chats/data/message_mapper.dart';
import 'package:zync/features/chats/domain/chat.dart';
import 'package:zync/features/chats/domain/delivery_status.dart';
import 'package:zync/features/chats/domain/message.dart';

DateTime t(int s) => DateTime(2026, 1, 1, 0, 0, s);

Message msg({DateTime? at, bool pending = false, String sender = 'ana'}) =>
    Message(
      id: 'm',
      chatId: 'c',
      senderId: sender,
      type: MessageType.text,
      text: 'hola',
      createdAt: at,
      isPending: pending,
    );

Chat chat(Map<String, MemberState> state, {ChatType type = ChatType.group}) =>
    Chat(
      id: 'c',
      type: type,
      members: const ['ana', 'beto', 'carla'],
      memberState: state,
    );

void main() {
  group('deliveryStatusOf', () {
    test('pendiente sin confirmar', () {
      expect(
        deliveryStatusOf(msg(pending: true, at: t(1)), chat({})),
        DeliveryStatus.pending,
      );
      expect(deliveryStatusOf(msg(), chat({})), DeliveryStatus.pending);
    });
    test('enviado → entregado → leído', () {
      final m = msg(at: t(10));
      expect(deliveryStatusOf(m, chat({})), DeliveryStatus.sent);
      expect(
        deliveryStatusOf(
          m,
          chat({
            'beto': MemberState(deliveredAt: t(11)),
            'carla': MemberState(deliveredAt: t(9)),
          }),
        ),
        DeliveryStatus.sent,
      );
      expect(
        deliveryStatusOf(
          m,
          chat({
            'beto': MemberState(deliveredAt: t(11)),
            'carla': MemberState(readAt: t(12)),
          }),
        ),
        DeliveryStatus.delivered,
      );
      expect(
        deliveryStatusOf(
          m,
          chat({
            'beto': MemberState(readAt: t(10)),
            'carla': MemberState(readAt: t(12)),
          }),
        ),
        DeliveryStatus.read,
      );
    });
    test('canales solo indican enviado', () {
      expect(
        deliveryStatusOf(
          msg(at: t(1)),
          chat({'beto': MemberState(readAt: t(5))}, type: ChatType.channel),
        ),
        DeliveryStatus.sent,
      );
    });
  });

  group('Chat', () {
    test('permisos de canal', () {
      const c = Chat(
        id: 'c',
        type: ChatType.channel,
        members: ['a', 'b'],
        admins: ['a'],
      );
      expect(c.canPost('a'), isTrue);
      expect(c.canPost('b'), isFalse);
      expect(c.canPost('x'), isFalse);
    });
    test('"escribiendo" de RTDB: ignora valores no válidos', () {
      expect(RealtimeTypingRepository.parse({'b': 1000, 'x': 'basura', 3: 5}), {
        'b': DateTime.fromMillisecondsSinceEpoch(1000),
      });
      expect(RealtimeTypingRepository.parse(null), isEmpty);
    });
    test('otro miembro en chat directo', () {
      const c = Chat(id: 'c', type: ChatType.direct, members: ['a', 'b']);
      expect(c.otherMemberId('a'), 'b');
    });
    test('silencio temporal', () {
      final s = ChatSettings(muted: true, mutedUntil: t(10));
      expect(s.isMutedAt(t(5)), isTrue);
      expect(s.isMutedAt(t(11)), isFalse);
      expect(const ChatSettings(muted: true).isMutedAt(t(99)), isTrue);
    });
  });

  group('Message', () {
    test('resumen de reacciones', () {
      const m = Message(
        id: 'm',
        chatId: 'c',
        senderId: 'a',
        type: MessageType.text,
        reactions: {'a': '🔥', 'b': '👍', 'c': '🔥'},
      );
      expect(
        m.reactionSummary.first,
        isA<MapEntry<String, int>>()
            .having((e) => e.key, 'emoji', '🔥')
            .having((e) => e.value, 'n', 2),
      );
    });
    test('vista previa', () {
      const voice = Message(
        id: 'm',
        chatId: 'c',
        senderId: 'a',
        type: MessageType.voice,
      );
      expect(voice.preview, '🎤 Mensaje de voz');
      const deleted = Message(
        id: 'm',
        chatId: 'c',
        senderId: 'a',
        type: MessageType.text,
        text: 'secreto',
        deletedForAll: true,
      );
      expect(deleted.preview, 'Mensaje eliminado');
    });
  });

  group('mappers', () {
    test('mensaje con adjunto, respuesta y transcripción', () {
      final m = MessageMapper.fromFirestore('m1', 'c1', {
        'senderId': 'ana',
        'type': 'voice',
        'enc': 'none',
        'attachment': {
          'url': 'https://x',
          'storagePath': 'chats/c1/voice/a.m4a',
          'mimeType': 'audio/mp4',
          'sizeBytes': 1200,
          'durationMs': 4300,
          'waveform': [0.1, 2, -1],
        },
        'replyTo': {
          'messageId': 'm0',
          'senderId': 'beto',
          'preview': 'hola',
          'type': 'text',
        },
        'reactions': {'beto': '❤️', 'bad': 3},
        'transcript': {'status': 'done', 'text': 'hola', 'lang': 'es'},
        'createdAt': Timestamp.fromDate(t(3)),
      });
      expect(m.type, MessageType.voice);
      expect(m.attachment!.duration, const Duration(milliseconds: 4300));
      expect(m.attachment!.waveform, [0.1, 1.0, 0.0]);
      expect(m.replyTo!.messageId, 'm0');
      expect(m.reactions, {'beto': '❤️'});
      expect(m.transcript!.status, TranscriptStatus.done);
      expect(m.createdAt, t(3));
    });

    test('documento nuevo usa serverTimestamp y campos iniciales', () {
      final map = MessageMapper.toFirestore(
        senderId: 'ana',
        message: const OutgoingMessage(
          chatId: 'c',
          type: MessageType.text,
          text: 'hola',
        ),
        encryptedText: 'hola',
        encryption: 'none',
        keywords: const ['hola'],
      );
      expect(map['createdAt'], isA<FieldValue>());
      expect(map['reactions'], isEmpty);
      expect(map['deletedFor'], isEmpty);
      expect(map['deletedForAll'], isFalse);
    });

    test('chat con estados y no leídos', () {
      final c = ChatMapper.fromFirestore('c1', {
        'type': 'group',
        'members': ['a', 'b'],
        'admins': ['a'],
        'memberState': {
          'b': {'readAt': Timestamp.fromDate(t(5))},
        },
        'unread': {'a': 3, 'b': 'no'},
        'lastMessage': {
          'id': 'm',
          'senderId': 'a',
          'type': 'image',
          'preview': '📷 Foto',
        },
      });
      expect(c.type, ChatType.group);
      expect(c.memberState['b']!.readAt, t(5));
      expect(c.unreadFor('a'), 3);
      expect(c.unreadFor('b'), 0);
      expect(c.lastMessage!.type, MessageType.image);
    });
  });
}
