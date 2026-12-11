/// Preferencias de notificación (`users/{uid}/private/settings.notifications`).
/// Las respeta el servidor al enviar cada push.
class NotificationSettings {
  const NotificationSettings({
    this.messages = true,
    this.groups = true,
    this.activity = true,
    this.preview = true,
  });

  static const defaults = NotificationSettings();

  /// Mensajes de chats individuales.
  final bool messages;

  /// Mensajes de grupos y canales.
  final bool groups;

  /// Reacciones, respuestas a historias, grupos y contactos nuevos.
  final bool activity;

  /// Mostrar el texto del mensaje en la notificación.
  final bool preview;

  NotificationSettings copyWith({
    bool? messages,
    bool? groups,
    bool? activity,
    bool? preview,
  }) => NotificationSettings(
    messages: messages ?? this.messages,
    groups: groups ?? this.groups,
    activity: activity ?? this.activity,
    preview: preview ?? this.preview,
  );

  Map<String, bool> toMap() => {
    'messages': messages,
    'groups': groups,
    'activity': activity,
    'preview': preview,
  };

  @override
  bool operator ==(Object other) =>
      other is NotificationSettings &&
      other.messages == messages &&
      other.groups == groups &&
      other.activity == activity &&
      other.preview == preview;

  @override
  int get hashCode => Object.hash(messages, groups, activity, preview);
}
