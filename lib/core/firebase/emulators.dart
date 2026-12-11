import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Conecta los SDK a Firebase Emulator Suite. Se llama en cada isolate que
/// use Firebase (la app y el manejador de push en segundo plano).
Future<void> connectFirebaseEmulators(String host) async {
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  await FirebaseStorage.instance.useStorageEmulator(host, 9199);
  FirebaseDatabase.instance.useDatabaseEmulator(host, 9000);
  FirebaseFunctions.instance.useFunctionsEmulator(host, 5001);
  debugPrint('Conectado a Firebase Emulator Suite en $host');
}
