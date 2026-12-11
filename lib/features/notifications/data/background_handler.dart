import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/firebase/emulators.dart';
import '../../../firebase_options.dart';
import '../../chats/data/firestore_chat_repository.dart';

/// Push recibido con la app en segundo plano o cerrada. Corre en un isolate
/// aparte: el sistema ya muestra la notificación; aquí solo se confirma la
/// entrega del mensaje (doble check gris para el remitente).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  final chatId = message.data['chatId'];
  if (message.data['type'] != 'message' || chatId is! String) return;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    final config = AppConfig.fromEnvironment();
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
