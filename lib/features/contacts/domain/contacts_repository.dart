import '../../../core/errors/result.dart';

abstract interface class ContactsRepository {
  Stream<List<String>> watchContactIds(String uid);

  Future<Result<void>> addContact(String uid, String contactUid);

  Future<Result<void>> removeContact(String uid, String contactUid);
}
