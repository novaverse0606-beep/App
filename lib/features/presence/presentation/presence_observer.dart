import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/application/session.dart';
import '../application/presence_providers.dart';

/// Marca al usuario "en línea" mientras la app está en primer plano y con
/// sesión; "desconectado" al pasar a segundo plano. Si la app muere o pierde
/// red, Realtime Database aplica la desconexión registrada.
class PresenceObserver extends ConsumerStatefulWidget {
  const PresenceObserver({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PresenceObserver> createState() => _PresenceObserverState();
}

class _PresenceObserverState extends ConsumerState<PresenceObserver>
    with WidgetsBindingObserver {
  String? _onlineUid;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    final session = ref.read(sessionProvider);
    final uid = session is SessionReady ? session.user.uid : null;
    final target = _foreground ? uid : null;
    if (target == _onlineUid) return;
    final repo = ref.read(presenceRepositoryProvider);
    final previous = _onlineUid;
    _onlineUid = target;
    unawaited(() async {
      try {
        if (previous != null && target == null) await repo.goOffline(previous);
        if (target != null) await repo.goOnline(target);
      } catch (e) {
        // La presencia nunca debe bloquear la app.
        debugPrint('Presencia: $e');
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider, (_, _) => _sync());
    return widget.child;
  }
}
