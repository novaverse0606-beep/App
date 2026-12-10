import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/app_failure.dart';
import 'package:zync/features/profile/data/firestore_profile_repository.dart';

import '../../fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FakeMediaRepository media;
  late FirestoreProfileRepository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    media = FakeMediaRepository();
    repo = FirestoreProfileRepository(db, media);
  });

  test('crea perfil y reserva el username', () async {
    final r = await repo.createProfile(
      uid: 'u1',
      username: 'Ana_99',
      displayName: ' Ana ',
    );
    expect(r.valueOrNull!.username, 'ana_99');
    expect((await db.doc('usernames/ana_99').get()).data(), {'uid': 'u1'});
    final user = (await db.doc('users/u1').get()).data()!;
    expect(user['displayName'], 'Ana');
    expect(user['searchKeys'], containsAll(['a', 'an', 'ana']));
  });

  test('no permite usernames repetidos', () async {
    await repo.createProfile(uid: 'u1', username: 'ana', displayName: 'Ana');
    final r = await repo.createProfile(
      uid: 'u2',
      username: 'ana',
      displayName: 'Otra',
    );
    expect(r.failureOrNull, isA<ConflictFailure>());
    expect((await db.doc('users/u2').get()).exists, isFalse);
  });

  test('valida antes de escribir', () async {
    final r = await repo.createProfile(
      uid: 'u1',
      username: 'a!',
      displayName: 'Ana',
    );
    expect(r.failureOrNull, isA<ValidationFailure>());
  });

  test('disponibilidad', () async {
    await repo.createProfile(uid: 'u1', username: 'ana', displayName: 'Ana');
    expect((await repo.isUsernameAvailable('ANA')).valueOrNull, isFalse);
    expect((await repo.isUsernameAvailable('beto')).valueOrNull, isTrue);
    expect((await repo.isUsernameAvailable('x')).valueOrNull, isFalse);
  });

  test('cambia username liberando el anterior', () async {
    await repo.createProfile(uid: 'u1', username: 'ana', displayName: 'Ana');
    await repo.createProfile(uid: 'u2', username: 'beto', displayName: 'Beto');
    expect(
      (await repo.changeUsername('u1', 'beto')).failureOrNull,
      isA<ConflictFailure>(),
    );
    expect((await repo.changeUsername('u1', 'ana_nueva')).isOk, isTrue);
    expect((await db.doc('usernames/ana').get()).exists, isFalse);
    expect((await db.doc('usernames/ana_nueva').get()).data(), {'uid': 'u1'});
    final user = (await db.doc('users/u1').get()).data()!;
    expect(user['username'], 'ana_nueva');
    expect(user['searchKeys'], contains('ana_nueva'));
  });

  test('actualiza nombre, bio y claves de búsqueda', () async {
    await repo.createProfile(uid: 'u1', username: 'ana', displayName: 'Ana');
    final r = await repo.updateProfile(
      'u1',
      displayName: 'Ana María',
      bio: ' Hola ',
    );
    expect(r.isOk, isTrue);
    final user = (await db.doc('users/u1').get()).data()!;
    expect(user['bio'], 'Hola');
    expect(user['searchKeys'], contains('maria'));
  });

  test('sube foto nueva y borra la anterior', () async {
    await repo.createProfile(uid: 'u1', username: 'ana', displayName: 'Ana');
    final file = File('foto.jpg');
    await repo.updateProfile('u1', photo: file);
    final firstUrl =
        (await db.doc('users/u1').get()).data()!['photoUrl'] as String;
    expect(media.uploads.single, startsWith('users/u1/avatar/'));
    expect(media.deletes, isEmpty);

    await repo.updateProfile('u1', removePhoto: true);
    expect((await db.doc('users/u1').get()).data()!['photoUrl'], isNull);
    expect(media.deletes.single, media.uploads.single);
    expect(firstUrl, contains('avatar'));
  });

  test('busca por prefijo y varias palabras', () async {
    await repo.createProfile(
      uid: 'u1',
      username: 'ana_99',
      displayName: 'Ana López',
    );
    await repo.createProfile(
      uid: 'u2',
      username: 'andres',
      displayName: 'Andrés Pérez',
    );
    expect((await repo.searchUsers('an')).valueOrNull!.length, 2);
    expect((await repo.searchUsers('@ana')).valueOrNull!.single.uid, 'u1');
    expect((await repo.searchUsers('andrés pe')).valueOrNull!.single.uid, 'u2');
    expect((await repo.searchUsers('  ')).valueOrNull, isEmpty);
  });
}
