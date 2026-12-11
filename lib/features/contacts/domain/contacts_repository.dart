import '../../../core/errors/result.dart';
import 'contact.dart';

abstract interface class ContactsRepository {
  Stream<List<Contact>> watchContacts(String uid);

  /// Ids de contactos en una lectura (p. ej. al publicar una historia).
  Future<Result<List<String>>> contactIds(String uid);

  Future<Result<void>> addContact(String uid, String contactUid);

  Future<Result<void>> removeContact(String uid, String contactUid);
}
