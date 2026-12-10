import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart' hide Result;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mocktail/mocktail.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/core/firebase/firebase_providers.dart';
import 'package:zync/features/auth/application/session.dart';
import 'package:zync/features/media/domain/media_repository.dart';
import 'package:zync/features/presence/application/presence_providers.dart';
import 'package:zync/features/presence/domain/presence_repository.dart';
import 'package:zync/features/presence/domain/user_presence.dart';
import 'package:zync/features/profile/application/profile_providers.dart';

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

/// Entorno de prueba con Firebase simulado.
class TestBackend {
  TestBackend({MockFirebaseAuth? auth})
    : auth = auth ?? MockFirebaseAuth(),
      db = FakeFirebaseFirestore();

  final MockFirebaseAuth auth;
  final FakeFirebaseFirestore db;
  final media = FakeMediaRepository();
  final presence = FakePresenceRepository();
  final functions = MockFunctions();

  List<Override> get overrides => [
    firebaseAuthProvider.overrideWithValue(auth),
    firestoreProvider.overrideWithValue(db),
    cloudFunctionsProvider.overrideWithValue(functions),
    mediaRepositoryProvider.overrideWithValue(media),
    presenceRepositoryProvider.overrideWithValue(presence),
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
