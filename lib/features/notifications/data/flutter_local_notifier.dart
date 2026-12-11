import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/push_messaging.dart';

/// [LocalNotifier] con flutter_local_notifications. El canal `messages`
/// es el mismo que usa el servidor (`android.notification.channelId`) y el
/// declarado por defecto en AndroidManifest.xml.
class FlutterLocalNotifier implements LocalNotifier {
  FlutterLocalNotifier([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const channel = AndroidNotificationChannel(
    'messages',
    'Mensajes',
    description: 'Mensajes nuevos, reacciones y actividad.',
    importance: Importance.high,
  );

  static PushMessage? _decode(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final raw = jsonDecode(payload);
      if (raw is! Map) return null;
      return PushMessage(
        data: {for (final e in raw.entries) '${e.key}': '${e.value}'},
      );
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> init(void Function(PushMessage message) onTap) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // El permiso lo pide FirebaseMessaging.requestPermission.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final message = _decode(r.payload);
        if (message != null) onTap(message);
      },
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  @override
  Future<void> show(PushMessage message) {
    // Una notificación por chat: la nueva reemplaza a la anterior.
    final key = message.chatId ?? message.data['id'] ?? message.type ?? '';
    return _plugin.show(
      id: key.hashCode & 0x7fffffff,
      title: message.title,
      body: message.body,
      payload: jsonEncode(message.data),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: Importance.high,
          priority: Priority.high,
          color: AppColors.lime,
          category: AndroidNotificationCategory.message,
        ),
        iOS: const DarwinNotificationDetails(threadIdentifier: 'zync'),
      ),
    );
  }

  @override
  Future<PushMessage?> launchMessage() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return _decode(details.notificationResponse?.payload);
  }
}
