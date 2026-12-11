import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/errors/result.dart';
import 'package:zync/features/contacts/application/contacts_providers.dart';
import 'package:zync/features/contacts/data/firestore_contacts_repository.dart';
import 'package:zync/features/profile/domain/app_user.dart';

import '../../fakes.dart';

void main() {
  test('agrega, lista y quita contactos', () async {
    final backend = await TestBackend.signedInWithProfile();
    final repo = FirestoreContactsRepository(backend.db);
    expect(await repo.addContact('u1', 'u2'), isA<Ok<void>>());
    expect(await repo.addContact('u1', 'u3'), isA<Ok<void>>());
    expect(await repo.addContact('u1', 'u1'), isA<Err<void>>());

    final contacts = await repo.watchContacts('u1').first;
    expect(contacts.map((c) => c.uid), unorderedEquals(['u2', 'u3']));
    expect(contacts.first.addedAt, isNotNull);
    expect((await repo.contactIds('u1')).valueOrNull, hasLength(2));

    await repo.removeContact('u1', 'u2');
    expect((await repo.contactIds('u1')).valueOrNull, ['u3']);
  });

  test('perfiles de contactos ordenados por nombre (sin tildes)', () async {
    final backend = await TestBackend.signedInWithProfile();
    final db = backend.db;
    await db.doc('users/u2').set({'username': 'zoe', 'displayName': 'Zoe'});
    await db.doc('users/u3').set({'username': 'al', 'displayName': 'Álvaro'});
    await db.doc('users/u4').set({'username': 'be', 'displayName': 'Beto'});
    for (final u in ['u2', 'u3', 'u4']) {
      await db.doc('users/u1/contacts/$u').set({'addedAt': DateTime(2026)});
    }
    final c = await backend.readyContainer();
    addTearDown(c.dispose);
    c.listen(contactUsersProvider, (_, _) {});
    List<String> names() => [
      for (final u in c.read(contactUsersProvider).value ?? const <AppUser>[])
        u.displayName,
    ];
    for (var i = 0; i < 50 && names().length < 3; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(names(), ['Álvaro', 'Beto', 'Zoe']);
    expect(c.read(contactIdsProvider), {'u2', 'u3', 'u4'});
  });

  test('filtra por nombre o @usuario', () {
    const users = [
      AppUser(uid: '1', username: 'beto_r', displayName: 'Beto Ruiz'),
      AppUser(uid: '2', username: 'carla', displayName: 'Carla Peña'),
    ];
    expect(filterUsers(users, 'pena').single.uid, '2');
    expect(filterUsers(users, '@beto').single.uid, '1');
    expect(filterUsers(users, ''), users);
    expect(filterUsers(users, 'zz'), isEmpty);
  });
}
