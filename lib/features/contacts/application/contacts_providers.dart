import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/utils/search_keys.dart';
import '../../auth/application/session.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/app_user.dart';
import '../data/firestore_contacts_repository.dart';
import '../domain/contact.dart';
import '../domain/contacts_repository.dart';

final contactsRepositoryProvider = Provider<ContactsRepository>(
  (ref) => FirestoreContactsRepository(ref.watch(firestoreProvider)),
);

/// Contactos del usuario actual en tiempo real.
final contactsProvider = StreamProvider<List<Contact>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(contactsRepositoryProvider).watchContacts(uid);
});

/// Ids de contactos, para saber rápido si alguien es contacto.
final contactIdsProvider = Provider<Set<String>>(
  (ref) => {
    for (final c in ref.watch(contactsProvider).value ?? const <Contact>[])
      c.uid,
  },
);

/// Perfiles de los contactos ordenados por nombre. Los que aún cargan (o
/// borraron su cuenta) se omiten.
final contactUsersProvider = Provider<AsyncValue<List<AppUser>>>((ref) {
  return ref.watch(contactsProvider).whenData((contacts) {
    final users = [
      for (final c in contacts) ?ref.watch(userProvider(c.uid)).value,
    ];
    users.sort(
      (a, b) =>
          SearchKeys.normalize(a.displayName)
              .compareTo(SearchKeys.normalize(b.displayName)),
    );
    return users;
  });
});

/// Filtra perfiles por nombre o @usuario (sin tildes ni mayúsculas).
List<AppUser> filterUsers(List<AppUser> users, String query) {
  final q = SearchKeys.normalize(query).replaceAll('@', '');
  if (q.isEmpty) return users;
  return [
    for (final u in users)
      if (SearchKeys.normalize(u.displayName).contains(q) ||
          u.username.contains(q))
        u,
  ];
}
