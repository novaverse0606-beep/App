import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Barras de la forma de onda. Las anteriores a [progress] se pintan en
/// [activeColor] (lo ya escuchado).
class WaveformBars extends StatelessWidget {
  const WaveformBars({
    super.key,
    required this.levels,
    this.progress = 0,
    this.height = 32,
    this.activeColor = AppColors.lime,
    this.inactiveColor = AppColors.greyFaint,
    this.alignEnd = false,
  });

  final List<double> levels;
  final double progress;
  final double height;
  final Color activeColor;
  final Color inactiveColor;

  /// En vivo las barras nuevas entran por la derecha.
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: CustomPaint(
      size: Size.infinite,
      painter: _WaveformPainter(
        levels: levels,
        progress: progress,
        active: activeColor,
        inactive: inactiveColor,
        alignEnd: alignEnd,
      ),
    ),
  );
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.levels,
    required this.progress,
    required this.active,
    required this.inactive,
    required this.alignEnd,
  });

  final List<double> levels;
  final double progress;
  final Color active;
  final Color inactive;
  final bool alignEnd;

  static const barWidth = 3.0;
  static const gap = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (levels.isEmpty || size.width <= 0) return;
    final slots = ((size.width + gap) / (barWidth + gap)).floor();
    if (slots <= 0) return;
    // Remuestrea al número de barras que caben.
    final bars = <double>[];
    if (alignEnd) {
      final start = levels.length > slots ? levels.length - slots : 0;
      bars.addAll(levels.sublist(start));
    } else {
      for (var i = 0; i < slots; i++) {
        bars.add(levels[(i * levels.length / slots).floor()]);
      }
    }
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth;
    final offset = alignEnd ? size.width - bars.length * (barWidth + gap) : 0.0;
    for (var i = 0; i < bars.length; i++) {
      final x = offset + i * (barWidth + gap) + barWidth / 2;
      final h = (bars[i].clamp(0.05, 1.0) * size.height).clamp(
        barWidth,
        size.height,
      );
      final played = !alignEnd && (i + 0.5) / bars.length <= progress;
      paint.color = alignEnd ? active : (played ? active : inactive);
      final top = (size.height - h) / 2 + barWidth / 2;
      final bottom = (size.height + h) / 2 - barWidth / 2;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), paint);
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.levels != levels ||
      old.progress != progress ||
      old.active != active ||
      old.inactive != inactive;
}
