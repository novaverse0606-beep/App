import 'dart:async';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart' hide Result;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mocktail/mocktail.dart';
import 'package:zync/ai_core/ai_core.dart';
import 'package:zync/core/errors/app_failure.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/core/firebase/firebase_providers.dart';
import 'package:zync/features/auth/application/session.dart';
import 'package:zync/features/media/domain/media_repository.dart';
import 'package:zync/features/notifications/application/notification_providers.dart';
import 'package:zync/features/notifications/domain/push_messaging.dart';
import 'package:zync/features/chats/application/chat_providers.dart';
import 'package:zync/features/chats/domain/typing_repository.dart';
import 'package:zync/features/presence/application/presence_providers.dart';
import 'package:zync/features/presence/domain/presence_repository.dart';
import 'package:zync/features/presence/domain/user_presence.dart';
import 'package:zync/features/profile/application/profile_providers.dart';
import 'package:zync/features/voice/application/voice_providers.dart';
import 'package:zync/features/voice/domain/audio_engine.dart';
import 'package:zync/features/voice/domain/voice_recorder.dart';

class MockFunctions extends Mock implements FirebaseFunctions {}

/// Simula Storage: registra subidas y borrados.
class FakeMediaRepository implements MediaRepository {
  final uploads = <String>[];
  final deletes = <String>[];
  final copies = <String>[];

  @override
  Future<Result<UploadedFile>> upload({
    required File file,
    required String storagePath,
    required String mimeType,
    UploadProgress? onProgress,
  }) async {
    uploads.add(storagePath);
    onProgress?.call(1);
    return Result.ok(
      UploadedFile(
        url:
            'https://firebasestorage.googleapis.com/v0/b/x/o/'
            '${Uri.encodeComponent(storagePath)}?alt=media',
        storagePath: storagePath,
        mimeType: mimeType,
        sizeBytes: 10,
      ),
    );
  }

  @override
  Future<Result<UploadedFile>> copy({
    required String fromPath,
    required String toPath,
    required String mimeType,
  }) async {
    copies.add('$fromPath -> $toPath');
    return Result.ok(
      UploadedFile(
        url: 'https://example.test/${Uri.encodeComponent(toPath)}',
        storagePath: toPath,
        mimeType: mimeType,
        sizeBytes: 10,
      ),
    );
  }

  @override
  Future<Result<void>> delete(String storagePath) async {
    deletes.add(storagePath);
    return const Result.ok(null);
  }
}

/// "Escribiendo…" en memoria; [writes] registra cada llamada.
class FakeTypingRepository implements TypingRepository {
  final writes = <String>[];
  final _state = <String, Map<String, DateTime>>{};
  final _changes = StreamController<String>.broadcast();
  DateTime Function() now = DateTime.now;

  Map<String, DateTime> of(String chatId) => Map.of(_state[chatId] ?? {});

  /// Simula que otro miembro escribe.
  void set(String chatId, String uid, {required bool typing}) {
    final chat = _state.putIfAbsent(chatId, () => {});
    typing ? chat[uid] = now() : chat.remove(uid);
    _changes.add(chatId);
  }

  @override
  Stream<Map<String, DateTime>> watch(String chatId) async* {
    yield of(chatId);
    yield* _changes.stream.where((c) => c == chatId).map((_) => of(chatId));
  }

  @override
  Future<void> setTyping(
    String chatId,
    String uid, {
    required bool typing,
  }) async {
    writes.add('$chatId:$uid:$typing');
    set(chatId, uid, typing: typing);
  }
}

class FakePresenceRepository implements PresenceRepository {
  final events = <String>[];

  @override
  Future<void> goOnline(String uid) async => events.add('online:$uid');

  @override
  Future<void> goOffline(String uid) async => events.add('offline:$uid');

  @override
  Stream<UserPresence> watchPresence(String uid) =>
      Stream.value(UserPresence.unknown);
}

// ignore_for_file: close_sinks (los fakes viven lo que dura cada prueba)

/// Grabador simulado: crea un archivo real en el directorio temporal.
class FakeVoiceRecorder implements VoiceRecorder {
  final levelsController = StreamController<double>.broadcast();
  final calls = <String>[];
  String? path;

  @override
  Future<void> start() async {
    calls.add('start');
    path =
        '${Directory.systemTemp.path}/fake_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
    File(path!).writeAsBytesSync(List.filled(64, 1));
  }

  @override
  Stream<double> levels() => levelsController.stream;

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<String?> stop() async {
    calls.add('stop');
    return path;
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    final p = path;
    if (p != null && File(p).existsSync()) File(p).deleteSync();
  }

  @override
  Future<void> dispose() async => calls.add('dispose');
}

class FakeMicPermission implements MicPermission {
  MicAccess access = MicAccess.granted;
  int settingsOpened = 0;

  @override
  Future<MicAccess> request() async => access;

  @override
  Future<void> openSettings() async => settingsOpened++;
}

class FakeAudioEngine implements AudioEngine {
  final positionController = StreamController<Duration>.broadcast();
  final stateController = StreamController<EngineState>.broadcast();
  final calls = <String>[];
  Duration duration = const Duration(seconds: 12);

  @override
  Future<Duration?> load(String url) async {
    calls.add('load:$url');
    return duration;
  }

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> seek(Duration position) async =>
      calls.add('seek:${position.inMilliseconds}');

  @override
  Future<void> setSpeed(double speed) async => calls.add('speed:$speed');

  @override
  Stream<Duration> get positions => positionController.stream;

  @override
  Stream<EngineState> get states => stateController.stream;

  @override
  Future<void> dispose() async => calls.add('dispose');
}

/// FCM simulado: [register] emite [fid] por [onRegistered].
class FakePushMessaging implements PushMessaging {
  final foreground = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();
  final registered = StreamController<String>.broadcast();
  final calls = <String>[];
  bool grant = true;
  String fid = 'fid-1';
  PushMessage? initial;

  @override
  Future<bool> requestPermission() async {
    calls.add('permission');
    return grant;
  }

  @override
  Future<void> register() async {
    calls.add('register');
    registered.add(fid);
  }

  @override
  Future<void> unregister() async => calls.add('unregister');

  final topics = <String>{};

  @override
  Future<void> subscribe(String topic) async {
    calls.add('subscribe:$topic');
    topics.add(topic);
  }

  @override
  Future<void> unsubscribe(String topic) async {
    calls.add('unsubscribe:$topic');
    topics.remove(topic);
  }

  @override
  Stream<String> get onRegistered => registered.stream;

  @override
  Stream<PushMessage> get onForegroundMessage => foreground.stream;

  @override
  Stream<PushMessage> get onMessageOpened => opened.stream;

  @override
  Future<PushMessage?> initialMessage() async => initial;
}

class FakeLocalNotifier implements LocalNotifier {
  final shown = <PushMessage>[];
  void Function(PushMessage)? onTap;

  @override
  Future<void> init(void Function(PushMessage message) onTap) async =>
      this.onTap = onTap;

  @override
  Future<void> show(PushMessage message) async => shown.add(message);

  @override
  Future<PushMessage?> launchMessage() async => null;
}

class FakeTopicStore implements TopicStore {
  Set<String> saved = {};

  @override
  Future<Set<String>> load() async => {...saved};

  @override
  Future<void> save(Set<String> topics) async => saved = {...topics};
}

class FakeDeviceIdentity implements DeviceIdentity {
  @override
  Future<String> deviceId() async => 'device-1';
}

/// IA simulada: registra llamadas y responde lo configurado.
class FakeAiGateway implements AiGateway {
  final calls = <String>[];
  AssistantReply reply = const AssistantReply(answer: 'Respuesta de prueba');
  AppFailure? failure;

  @override
  Future<Result<AssistantReply>> ask(
    String question, {
    List<AiMessage> history = const [],
  }) async {
    calls.add('ask:$question:${history.length}');
    final f = failure;
    return f == null ? Result.ok(reply) : Result.err(f);
  }

  @override
  Future<Result<void>> remember(String text) async {
    calls.add('remember:$text');
    return const Result.ok(null);
  }

  @override
  Future<Result<LearnResult>> learn(String chatId) async {
    calls.add('learn:$chatId');
    return const Result.ok(LearnResult(added: 2, processed: 5));
  }

  @override
  Future<Result<String>> transcribe({
    required String chatId,
    required String messageId,
  }) async {
    calls.add('transcribe:$chatId/$messageId');
    return const Result.ok('hola');
  }
}

/// Reloj controlable.
class FakeClock {
  DateTime now = DateTime(2026, 12, 10, 12);

  void advance(Duration d) => now = now.add(d);
}

/// Entorno de prueba con Firebase simulado.
class TestBackend {
  TestBackend({MockFirebaseAuth? auth})
    : auth = auth ?? MockFirebaseAuth(),
      db = FakeFirebaseFirestore();

  final MockFirebaseAuth auth;
  final FakeFirebaseFirestore db;
  final media = FakeMediaRepository();
  final presence = FakePresenceRepository();
  final typing = FakeTypingRepository();
  final functions = MockFunctions();
  final recorders = <FakeVoiceRecorder>[];
  final mic = FakeMicPermission();
  final engine = FakeAudioEngine();
  final clock = FakeClock();
  final push = FakePushMessaging();
  final notifier = FakeLocalNotifier();
  final ai = FakeAiGateway();
  final topicStore = FakeTopicStore();

  /// Sustituciones adicionales de una prueba concreta.
  final extraOverrides = <Override>[];

  List<Override> get overrides => [
    firebaseAuthProvider.overrideWithValue(auth),
    firestoreProvider.overrideWithValue(db),
    cloudFunctionsProvider.overrideWithValue(functions),
    mediaRepositoryProvider.overrideWithValue(media),
    presenceRepositoryProvider.overrideWithValue(presence),
    typingRepositoryProvider.overrideWithValue(typing),
    voiceRecorderFactoryProvider.overrideWithValue(() {
      final r = FakeVoiceRecorder();
      recorders.add(r);
      return r;
    }),
    micPermissionProvider.overrideWithValue(mic),
    audioEngineFactoryProvider.overrideWithValue(() => engine),
    clockProvider.overrideWithValue(() => clock.now),
    pushMessagingProvider.overrideWithValue(push),
    localNotifierProvider.overrideWithValue(notifier),
    deviceIdentityProvider.overrideWithValue(FakeDeviceIdentity()),
    topicStoreProvider.overrideWithValue(topicStore),
    ...extraOverrides,
    aiGatewayProvider.overrideWithValue(ai),
  ];

  /// Usuario con sesión y perfil completo.
  static Future<TestBackend> signedInWithProfile({
    String uid = 'u1',
    String username = 'ana',
    String displayName = 'Ana López',
  }) async {
    final backend = TestBackend(
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: uid, email: '$username@zync.test'),
      ),
    );
    await backend.db.doc('users/$uid').set({
      'username': username,
      'displayName': displayName,
      'bio': '',
      'photoUrl': null,
      'searchKeys': ['a', 'an', 'ana'],
    });
    await backend.db.doc('usernames/$username').set({'uid': uid});
    return backend;
  }

  ProviderContainer container() {
    final c = ProviderContainer(overrides: overrides);
    return c;
  }

  /// Contenedor con la sesión ya cargada (`currentUidProvider` disponible).
  Future<ProviderContainer> readyContainer() async {
    final c = container();
    final sub = c.listen(sessionProvider, (_, _) {});
    for (var i = 0; i < 50 && c.read(sessionProvider) is! SessionReady; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    sub.close();
    // Mantiene la sesión escuchada durante toda la prueba.
    c.listen(sessionProvider, (_, _) {});
    return c;
  }
}

/// Archivo temporal real (las subidas simuladas solo leen la ruta).
File tempFile(String name) {
  final file = File(
    '${Directory.systemTemp.path}/zync_${DateTime.now().microsecondsSinceEpoch}_$name',
  )..writeAsBytesSync(const [1, 2, 3]);
  return file;
}
