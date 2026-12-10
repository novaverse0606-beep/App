import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Reduce ligeramente la escala mientras se presiona. Solo animación de
/// transformación (barata: no reconstruye hijos ni relayout).
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = 0.97,
  });

  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _set(bool v) {
    if (widget.enabled && v != _pressed) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _pressed ? widget.scale : 1,
      duration: AppDurations.of(context, AppDurations.fast),
      curve: AppCurves.standard,
      child: widget.child,
    ),
  );
}
