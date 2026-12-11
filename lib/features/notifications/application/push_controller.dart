import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/app_router.dart';
import '../../../app/router/app_routes.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../auth/application/session.dart';
import '../domain/push_messaging.dart';
import 'notification_providers.dart';

/// Conecta las notificaciones push mientras hay sesión: pide permiso,
/// registra el token, muestra los mensajes que llegan en primer plano y
/// abre la pantalla correcta al tocar una notificación.
class PushController {
  PushController(this._ref, this.uid);

  final Ref _ref;
  final String uid;
  final _subs = <StreamSubscription<Object?>>[];
  bool _disposed = false;

  /// `true` si el usuario concedió el permiso de notificaciones.
  bool permissionGranted = false;

  PushMessaging get _push => _ref.read(pushMessagingProvider);

  Future<void> start() async {
    try {
      final local = _ref.read(localNotifierProvider);
      await local.init(open);
      if (_disposed) return;

      _subs
        ..add(_push.onForegroundMessage.listen(_onForeground))
        ..add(_push.onMessageOpened.listen(open))
        ..add(
          _push.onRegistered.listen((fid) {
            if (_disposed || fid.isEmpty) return;
            unawaited(_ref.read(deviceRegistrarProvider).register(uid, fid));
          }),
        );

      permissionGranted = await _push.requestPermission();
      if (_disposed) return;
      await _push.register();
      if (_disposed) return;

      // Notificación que abrió la app desde cerrada.
      final initial =
          await _push.initialMessage() ?? await local.launchMessage();
      if (initial != null && !_disposed) open(initial);
    } catch (e, st) {
      // Sin Google Play Services, sin red, etc.: la app sigue funcionando.
      debugPrint('Notificaciones push no disponibles: $e\n$st');
    }
  }

  void _onForeground(PushMessage message) {
    // Los temas de canal también llegan a quien publicó.
    if (message.actorId == uid && message.type == 'message') return;
    final chatId = message.chatId;
    if (chatId != null && _ref.read(openChatsProvider).isOpen(chatId)) return;
    unawaited(_ref.read(localNotifierProvider).show(message));
  }

  /// Abre la pantalla de la notificación tocada.
  void open(PushMessage message) {
    if (_disposed) return;
    final router = _ref.read(routerProvider);
    final route = message.route;
    final current = router.routerDelegate.currentConfiguration.uri.path;
    if (current == route) return;
    if (route == AppRoutes.activity) {
      router.go(route);
    } else {
      unawaited(router.push<void>(route));
    }
  }

  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
  }
}

/// Vive mientras hay sesión (lo observa HomeShell).
final pushControllerProvider = Provider<PushController?>((ref) {
  final uid = ref.watch(
    sessionProvider.select((s) => s is SessionReady ? s.user.uid : null),
  );
  if (uid == null) return null;
  // El proyecto de demostración no puede recibir push reales.
  if (ref.watch(appConfigProvider).demoProject) return null;
  final controller = PushController(ref, uid);
  ref.onDispose(controller.dispose);
  unawaited(controller.start());
  return controller;
});
