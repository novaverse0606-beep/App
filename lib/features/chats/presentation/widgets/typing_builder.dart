import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_constants.dart';
import '../../domain/chat.dart';

/// Expone quién está escribiendo en [chat] y se reconstruye solo cuando la
/// marca caduca.
///
/// La caducidad se mide con el reloj local desde que se *recibió* cada
/// marca (no con la hora del servidor), así un reloj del móvil desajustado
/// no deja el indicador fijo ni lo oculta.
class TypingBuilder extends StatefulWidget {
  const TypingBuilder({
    super.key,
    required this.chat,
    required this.myUid,
    required this.builder,
  });

  final Chat chat;
  final String myUid;
  final Widget Function(BuildContext context, List<String> typingUids) builder;

  @override
  State<TypingBuilder> createState() => _TypingBuilderState();
}

class _TypingBuilderState extends State<TypingBuilder> {
  /// uid → (marca del servidor, momento local en que se recibió).
  final _seen = <String, (DateTime, DateTime)>{};
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  List<String> _active() {
    final now = DateTime.now();
    final typing = widget.chat.typing;
    _seen.removeWhere((uid, _) => !typing.containsKey(uid));
    for (final e in typing.entries) {
      if (e.key == widget.myUid) continue;
      final previous = _seen[e.key];
      if (previous == null || previous.$1 != e.value) {
        _seen[e.key] = (e.value, now);
      }
    }
    final active = <String>[];
    Duration? nextExpiry;
    for (final e in _seen.entries) {
      final left = AppLimits.typingTimeout - now.difference(e.value.$2);
      if (left > Duration.zero) {
        active.add(e.key);
        if (nextExpiry == null || left < nextExpiry) nextExpiry = left;
      }
    }
    _timer?.cancel();
    if (nextExpiry != null) {
      _timer = Timer(nextExpiry + const Duration(milliseconds: 50), () {
        if (mounted) setState(() {});
      });
    }
    return active;
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _active());
}
