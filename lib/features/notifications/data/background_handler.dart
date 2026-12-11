import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/firebase/emulators.dart';
import '../../../core/firebase/firebase_setup.dart';
import '../../chats/data/firestore_chat_repository.dart';

/// Push recibido con la app en segundo plano o cerrada. Corre en un isolate
/// aparte: el sistema ya muestra la notificación; aquí solo se confirma la
/// entrega del mensaje (doble check gris para el remitente).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  final chatId = message.data['chatId'];
  if (message.data['type'] != 'message' || chatId is! String) return;
  try {
    final config = AppConfig.fromEnvironment();
    await Firebase.initializeApp(options: resolveFirebaseOptions(config).$1);
    if (config.useEmulators) {
      await connectFirebaseEmulators(config.emulatorHost);
    }
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await FirestoreChatRepository(FirebaseFirestore.instance)
        .markDelivered(chatId, uid);
  } catch (e) {
    debugPrint('Push en segundo plano: $e');
  }
}
