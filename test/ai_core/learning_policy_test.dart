import 'package:flutter_test/flutter_test.dart';
import 'package:zync/ai_core/ai_core.dart';
import 'package:zync/features/chats/domain/chat.dart';
import 'package:zync/features/chats/domain/message.dart';

const chat = Chat(id: 'c1', type: ChatType.direct, members: ['ana', 'beto']);
const allowed = AiSettings(
  enabled: true,
  learningEnabled: true,
  authorizedChatIds: {'c1'},
);

Message m({
  String sender = 'ana',
  MessageType type = MessageType.text,
  String? text = 'Me gusta el café',
  bool deleted = false,
  String enc = 'none',
  List<String> deletedFor = const [],
  Transcript? transcript,
}) => Message(
  id: 'm',
  chatId: 'c1',
  senderId: sender,
  type: type,
  text: text,
  deletedForAll: deleted,
  encryption: enc,
  deletedFor: deletedFor,
  transcript: transcript,
);

LearningDenial? eval(
  AiSettings s,
  Message msg, {
  Chat c = chat,
  String owner = 'ana',
}) => LearningPolicy.evaluate(
  ownerUid: owner,
  settings: s,
  chat: c,
  message: msg,
);

void main() {
  test('desactivado por defecto', () {
    expect(eval(AiSettings.disabled, m()), LearningDenial.aiDisabled);
    expect(
      eval(const AiSettings(enabled: true), m()),
      LearningDenial.learningDisabled,
    );
  });

  test('permitido solo con todo autorizado', () {
    expect(eval(allowed, m()), isNull);
    expect(
      LearningPolicy.canLearn(
        ownerUid: 'ana',
        settings: allowed,
        chat: chat,
        message: m(),
      ),
      isTrue,
    );
  });

  test('nunca de chats ajenos aunque estén en la lista', () {
    expect(
      eval(allowed, m(sender: 'beto'), owner: 'carla'),
      LearningDenial.notAMember,
    );
  });

  test('chat no autorizado', () {
    expect(
      eval(allowed.copyWith(authorizedChatIds: {}), m()),
      LearningDenial.chatNotAuthorized,
    );
  });

  test('mensajes de otros excluidos por defecto', () {
    expect(
      eval(allowed, m(sender: 'beto')),
      LearningDenial.othersMessagesExcluded,
    );
    expect(
      eval(allowed.copyWith(includeOthersMessages: true), m(sender: 'beto')),
      isNull,
    );
  });

  test('eliminados, sin texto, cifrados', () {
    expect(eval(allowed, m(deleted: true)), LearningDenial.deleted);
    expect(eval(allowed, m(deletedFor: ['ana'])), LearningDenial.deleted);
    expect(
      eval(allowed, m(type: MessageType.image, text: null)),
      LearningDenial.unsupportedType,
    );
    expect(
      eval(allowed, m(type: MessageType.voice, text: null)),
      LearningDenial.unsupportedType,
    );
    expect(
      eval(
        allowed,
        m(
          type: MessageType.voice,
          text: null,
          transcript: const Transcript(
            status: TranscriptStatus.done,
            text: 'hola',
          ),
        ),
      ),
      isNull,
    );
    expect(eval(allowed, m(enc: 'x3dh-v1')), LearningDenial.encrypted);
  });

  test(
    'el programador aprende cada ${LearningScheduler.batchSize} mensajes',
    () async {
      final calls = <String>[];
      final sink = LearningScheduler((id) async => calls.add(id));
      const last = LastMessage(
        id: 'x',
        senderId: 'ana',
        type: MessageType.text,
        preview: 'hola',
      );
      for (var i = 0; i < LearningScheduler.batchSize * 2 - 1; i++) {
        sink.add(const MessageObserved('ana', chat: chat, lastMessage: last));
        await Future<void>.delayed(Duration.zero);
      }
      expect(calls, ['c1']);
      sink.add(const MessageObserved('ana', chat: chat, lastMessage: last));
      expect(calls, ['c1', 'c1']);
    },
  );
}
