import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/app_failure.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/core/config/app_config.dart';
import 'package:zync/core/firebase/firebase_error_mapper.dart';
import 'package:zync/core/firebase/firebase_setup.dart';
import 'package:zync/core/utils/chat_ids.dart';
import 'package:zync/core/utils/search_keys.dart';
import 'package:firebase_auth/firebase_auth.dart';

void main() {
  group('Result', () {
    test('fold y map', () {
      const ok = Result<int>.ok(2);
      expect(ok.map((v) => v * 3).valueOrNull, 6);
      const err = Result<int>.err(NotFoundFailure());
      expect(err.map((v) => v * 3).failureOrNull, isA<NotFoundFailure>());
      expect(
        err.fold((_) => 'ok', (f) => f.message),
        'No se encontró el elemento.',
      );
    });

    test('guard captura excepciones', () async {
      final r = await guard<int>(
        () async => throw StateError('x'),
        mapError: (e) => UnexpectedFailure(cause: e),
      );
      expect(r.isOk, isFalse);
      expect(r.failureOrNull!.cause, isA<StateError>());
    });
  });

  group('SearchKeys', () {
    test('normaliza tildes y mayúsculas', () {
      expect(SearchKeys.normalize('  Ángela Muñoz '), 'angela munoz');
    });

    test('prefijos de cada palabra', () {
      final keys = SearchKeys.prefixes(['ana_99', 'Ana López']);
      expect(
        keys,
        containsAll(['a', 'an', 'ana', 'ana_99', 'l', 'lo', 'lopez']),
      );
      expect(keys.toSet().length, keys.length);
    });

    test('keywords únicas, ≥ 2 caracteres y limitadas', () {
      expect(SearchKeys.keywords('Hola, hola! ¿Qué tal? y'), [
        'hola',
        'que',
        'tal',
      ]);
      final many = List.generate(50, (i) => 'p$i').join(' ');
      expect(SearchKeys.keywords(many).length, 30);
    });
  });

  group('directChatId', () {
    test('es simétrico', () {
      expect(directChatId('b', 'a'), 'direct_a_b');
      expect(directChatId('a', 'b'), directChatId('b', 'a'));
    });
    test('rechaza el mismo usuario', () {
      expect(() => directChatId('a', 'a'), throwsArgumentError);
    });
  });

  group('mapFirebaseError', () {
    test('auth', () {
      final f = mapFirebaseError(
        FirebaseAuthException(code: 'email-already-in-use'),
      );
      expect(f, isA<AuthFailure>());
      expect(f.message, contains('Ya existe'));
    });
    test('firestore', () {
      expect(
        mapFirebaseError(
          FirebaseException(plugin: 'x', code: 'permission-denied'),
        ),
        isA<PermissionFailure>(),
      );
      expect(
        mapFirebaseError(FirebaseException(plugin: 'x', code: 'unavailable')),
        isA<NetworkFailure>(),
      );
      expect(mapFirebaseError(Exception('?')), isA<UnexpectedFailure>());
    });
  });

  group('opciones de Firebase', () {
    test('sin configurar: proyecto demo solo con emuladores', () {
      const emulators = AppConfig(useEmulators: true, emulatorHost: 'h');
      final (options, demo) = resolveFirebaseOptions(emulators);
      expect(demo, isTrue);
      expect(options.projectId, startsWith('demo-'));
      expect(options.apiKey, hasLength(39));
      expect(
        () => resolveFirebaseOptions(
          const AppConfig(useEmulators: false, emulatorHost: 'h'),
        ),
        throwsA(isA<FirebaseNotConfiguredException>()),
      );
    });
  });
}
