import '../../../app/router/app_routes.dart';

/// Notificación recibida (o tocada) desde FCM o desde una notificación local.
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;

  /// Datos que envía el servidor: `type`, `chatId`, `messageId`, `storyId`,
  /// `actorId`. Ver `functions/src/notifications.ts`.
  final Map<String, String> data;

  String? get type => data['type'];
  String? get chatId => _nonEmpty(data['chatId']);
  String? get actorId => _nonEmpty(data['actorId']);

  static String? _nonEmpty(String? v) => v == null || v.isEmpty ? null : v;

  /// Pantalla que abre al tocarla.
  String get route {
    final chat = chatId;
    final actor = actorId;
    return switch (type) {
      'contact_added' when actor != null => AppRoutes.user(actor),
      _ when chat != null => AppRoutes.chat(chat),
      _ => AppRoutes.activity,
    };
  }
}

/// Mensajería push del sistema (FCM en Android/iOS).
abstract interface class PushMessaging {
  /// Pide permiso para mostrar notificaciones. `true` si se concedió.
  Future<bool> requestPermission();

  /// Registra esta instalación en FCM. Al completarse, [onRegistered]
  /// emite su identificador (Firebase Installation ID, FID), que es el
  /// destino de los envíos del servidor.
  Future<void> register();

  /// Da de baja esta instalación (al cerrar sesión).
  Future<void> unregister();

  /// FID de esta instalación cada vez que se registra o cambia.
  Stream<String> get onRegistered;

  /// Mensajes que llegan con la app en primer plano (el sistema no los
  /// muestra: lo hace [LocalNotifier]).
  Stream<PushMessage> get onForegroundMessage;

  /// Notificación tocada con la app en segundo plano.
  Stream<PushMessage> get onMessageOpened;

  /// Notificación que abrió la app desde cerrada.
  Future<PushMessage?> initialMessage();

  /// Suscribe esta instalación a un tema (canales públicos).
  Future<void> subscribe(String topic);

  Future<void> unsubscribe(String topic);
}

/// Temas a los que está suscrito este dispositivo (persisten entre sesiones
/// para poder darse de baja aunque la app se haya cerrado).
abstract interface class TopicStore {
  Future<Set<String>> load();

  Future<void> save(Set<String> topics);
}

/// Notificaciones locales (para mensajes en primer plano).
abstract interface class LocalNotifier {
  /// Prepara el canal y registra qué hacer al tocar una notificación.
  Future<void> init(void Function(PushMessage message) onTap);

  Future<void> show(PushMessage message);

  /// Notificación local que abrió la app desde cerrada, si la hubo.
  Future<PushMessage?> launchMessage();
}

/// Identificador estable de esta instalación (no del hardware).
abstract interface class DeviceIdentity {
  Future<String> deviceId();
}
