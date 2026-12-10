import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/features/profile/data/user_mapper.dart';
import 'package:zync/features/profile/domain/app_user.dart';

void main() {
  group('ProfileValidator.username', () {
    test('válidos', () {
      for (final u in ['ana', 'ana_99', 'a.b.c', 'ANA']) {
        expect(ProfileValidator.username(u), isNull, reason: u);
      }
    });
    test('inválidos', () {
      for (final u in [
        'ab',
        'a' * 25,
        'ana lópez',
        'ana!',
        '.ana',
        'ana.',
        'a..b',
      ]) {
        expect(ProfileValidator.username(u), isNotNull, reason: u);
      }
    });
  });

  test('displayName y bio', () {
    expect(ProfileValidator.displayName('  '), isNotNull);
    expect(ProfileValidator.displayName('Ana'), isNull);
    expect(ProfileValidator.bio('x' * 161), isNotNull);
  });

  test('iniciales', () {
    expect(
      const AppUser(
        uid: '1',
        username: 'ana',
        displayName: 'Ana López',
      ).initials,
      'AL',
    );
    expect(
      const AppUser(uid: '1', username: 'ana', displayName: '').initials,
      'A',
    );
  });

  test('UserMapper ida y vuelta', () {
    final user = UserMapper.fromFirestore('u1', {
      'username': 'ana',
      'displayName': 'Ana',
      'bio': 'Hola',
      'photoUrl': null,
      'createdAt': Timestamp.fromMillisecondsSinceEpoch(1000),
    });
    expect(user.createdAt, DateTime.fromMillisecondsSinceEpoch(1000));
    final map = UserMapper.toFirestore(user);
    expect(map['username'], 'ana');
    expect(map['searchKeys'], containsAll(['a', 'an', 'ana']));
    expect(map['createdAt'], isA<Timestamp>());
  });

  test('UserMapper tolera documentos incompletos', () {
    final user = UserMapper.fromFirestore('u1', {'username': 5});
    expect(user.username, '');
    expect(user.createdAt, isNull);
  });
}
