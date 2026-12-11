import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../auth/application/session.dart';
import '../data/firebase_push_messaging.dart';
import '../data/firestore_activity_repository.dart';
import '../data/firestore_device_repository.dart';
import '../data/flutter_local_notifier.dart';
import '../data/prefs_device_identity.dart';
import '../domain/activity_item.dart';
import '../domain/device.dart';
import '../domain/push_messaging.dart';
import 'channel_topics.dart';

final pushMessagingProvider = Provider<PushMessaging>(
  (ref) => FirebasePushMessaging(ref.watch(firebaseMessagingProvider)),
);

final localNotifierProvider = Provider<LocalNotifier>(
  (ref) => FlutterLocalNotifier(),
);

final topicStoreProvider = Provider<TopicStore>((ref) => PrefsTopicStore());

final deviceIdentityProvider = Provider<DeviceIdentity>(
  (ref) => PrefsDeviceIdentity(),
);

final deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => FirestoreDeviceRepository(ref.watch(firestoreProvider)),
);

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => FirestoreActivityRepository(ref.watch(firestoreProvider)),
);

/// Chats abiertos en pantalla: sus mensajes no generan notificación local.
/// No es reactivo a propósito (se consulta al llegar cada push).
class OpenChats {
  final _open = <String>[];

  void opened(String chatId) => _open.add(chatId);

  void closed(String chatId) => _open.remove(chatId);

  bool isOpen(String chatId) => _open.contains(chatId);
}

final openChatsProvider = Provider<OpenChats>((ref) => OpenChats());

/// Alta y baja de este dispositivo en `users/{uid}/devices`.
class DeviceRegistrar {
  DeviceRegistrar(this._ref);

  final Ref _ref;

  static String get platform => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'ios',
    TargetPlatform.android => 'android',
    final other => other.name.toLowerCase(),
  };

  Future<void> register(String uid, String fid) async {
    final id = await _ref.read(deviceIdentityProvider).deviceId();
    final result = await _ref
        .read(deviceRepositoryProvider)
        .register(
          uid,
          DeviceRegistration(
            deviceId: id,
            platform: platform,
            model: kIsWeb ? 'web' : Platform.operatingSystemVersion,
            appVersion: AppStrings.appVersion,
            fid: fid,
          ),
        );
    result.fold((_) {}, (f) => debugPrint('No se registró el dispositivo: $f'));
  }

  /// Al cerrar sesión: este dispositivo deja de recibir pushes de [uid].
  Future<void> unregister(String uid) async {
    try {
      final id = await _ref.read(deviceIdentityProvider).deviceId();
      await _ref.read(deviceRepositoryProvider).remove(uid, id);
      // Los temas no dependen de la cuenta: hay que darse de baja a mano.
      await _ref.read(channelTopicSyncProvider).clear();
      await _ref.read(pushMessagingProvider).unregister();
    } catch (e) {
      debugPrint('No se pudo dar de baja el dispositivo: $e');
    }
  }
}

final deviceRegistrarProvider = Provider<DeviceRegistrar>(DeviceRegistrar.new);

final activityProvider = StreamProvider<List<ActivityItem>>(
  (ref) => ref
      .watch(activityRepositoryProvider)
      .watch(ref.watch(currentUidProvider)),
);

final unreadActivityCountProvider = Provider<int>(
  (ref) => ref.watch(activityProvider).value?.where((i) => !i.read).length ?? 0,
);
