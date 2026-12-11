import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/device.dart';

class FirestoreDeviceRepository implements DeviceRepository {
  FirestoreDeviceRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, Object?>> _doc(String uid, String id) =>
      _db.doc('${FirestorePaths.devices(uid)}/$id');

  @override
  Future<Result<void>> register(String uid, DeviceRegistration device) =>
      guard(() async {
        final ref = _doc(uid, device.deviceId);
        final model = device.model.length > DeviceRegistration.maxModelLength
            ? device.model.substring(0, DeviceRegistration.maxModelLength)
            : device.model;
        final data = <String, Object?>{
          'platform': device.platform,
          'model': model,
          'appVersion': device.appVersion,
          'fid': device.fid,
          'lastActiveAt': FieldValue.serverTimestamp(),
        };
        final existing = await ref.get();
        if (existing.exists) {
          await ref.update(data);
        } else {
          await ref.set({...data, 'createdAt': FieldValue.serverTimestamp()});
        }
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> remove(String uid, String deviceId) =>
      guard(() => _doc(uid, deviceId).delete(), mapError: mapFirebaseError);
}
