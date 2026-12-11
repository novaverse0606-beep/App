import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../auth/application/session.dart';
import '../../chats/application/chat_providers.dart';
import '../../chats/domain/chat.dart';
import '../../settings/application/settings_providers.dart';
import '../domain/notification_settings.dart';
import '../domain/push_messaging.dart';
import 'notification_providers.dart';

/// Temas de FCM de un canal público (mismos nombres que `channelTopics` en
/// `functions/src/notifications.ts`): uno con vista previa y otro sin ella.
abstract final class ChannelTopics {
  static String preview(String chatId) => 'ch_${chatId}_p';
  static String private(String chatId) => 'ch_${chatId}_n';

  /// Temas a los que debe estar suscrito este dispositivo: uno por canal
  /// público del que es miembro, salvo si desactivó los avisos de grupos o
  /// silenció el canal.
  static Set<String> desired({
    required String uid,
    required List<Chat> chats,
    required Map<String, ChatSettings> settings,
    required NotificationSettings prefs,
    required DateTime now,
  }) {
    if (!prefs.groups) return const {};
    return {
      for (final c in chats)
        if (c.type == ChatType.channel &&
            c.isPublic &&
            c.members.contains(uid) &&
            !(settings[c.id]?.isMutedAt(now) ?? false))
          prefs.preview ? preview(c.id) : private(c.id),
    };
  }

  /// Próximo fin de silencio entre los canales, para volver a suscribirse.
  static DateTime? nextUnmute(
    List<Chat> chats,
    Map<String, ChatSettings> settings,
    DateTime now,
  ) {
    DateTime? next;
    for (final c in chats) {
      final until = settings[c.id]?.mutedUntil;
      if (c.type != ChatType.channel || until == null || !until.isAfter(now)) {
        continue;
      }
      if (next == null || until.isBefore(next)) next = until;
    }
    return next;
  }
}

/// Mantiene las suscripciones de este dispositivo a los temas de los canales
/// públicos. Los canales públicos reciben los push por tema (dos envíos por
/// publicación) en lugar de dispositivo a dispositivo; el resto de chats no
/// usa temas porque suscribirse a uno no exige permisos.
///
/// Limitación: si un silencio temporal caduca con la app cerrada, el canal
/// vuelve a sonar la próxima vez que se abra la app.
class ChannelTopicSync {
  ChannelTopicSync(this._push, this._store);

  final PushMessaging _push;
  final TopicStore _store;
  Future<void> _queue = Future.value();

  /// Aplica [desired] (en orden: nunca dos sincronizaciones a la vez).
  Future<void> sync(Set<String> desired) =>
      _queue = _queue.then((_) => _apply(desired));

  Future<void> _apply(Set<String> desired) async {
    final current = await _store.load();
    final next = {...current};
    for (final t in current.difference(desired)) {
      if (await _try(() => _push.unsubscribe(t))) next.remove(t);
    }
    for (final t in desired.difference(current)) {
      if (await _try(() => _push.subscribe(t))) next.add(t);
    }
    if (!setEquals(next, current)) await _store.save(next);
  }

  /// Al cerrar sesión: se da de baja de todos los temas.
  Future<void> clear() => sync(const {});

  static Future<bool> _try(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (e) {
      debugPrint('Tema de push: $e');
      return false;
    }
  }
}

final channelTopicSyncProvider = Provider<ChannelTopicSync>(
  (ref) => ChannelTopicSync(
    ref.watch(pushMessagingProvider),
    ref.watch(topicStoreProvider),
  ),
);

/// Vive mientras hay sesión (lo observa HomeShell): recalcula los temas
/// cuando cambian los chats, los silencios o los ajustes de notificación.
final channelTopicObserverProvider = Provider<void>((ref) {
  final uid = ref.watch(currentUidProvider);
  final chats = ref.watch(chatsProvider).value;
  final settings = ref.watch(chatSettingsProvider).value;
  final prefs = ref.watch(notificationSettingsProvider).value;
  if (chats == null || settings == null || prefs == null) return;
  final now = ref.read(clockProvider)();
  unawaited(
    ref
        .read(channelTopicSyncProvider)
        .sync(
          ChannelTopics.desired(
            uid: uid,
            chats: chats,
            settings: settings,
            prefs: prefs,
            now: now,
          ),
        ),
  );
  final unmute = ChannelTopics.nextUnmute(chats, settings, now);
  if (unmute != null) {
    final timer = Timer(
      unmute.difference(now) + const Duration(seconds: 1),
      ref.invalidateSelf,
    );
    ref.onDispose(timer.cancel);
  }
});
