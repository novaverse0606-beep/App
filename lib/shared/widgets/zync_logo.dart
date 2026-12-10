import 'package:material_ui/material_ui.dart';

import '../../core/config/app_constants.dart';
import '../../core/theme/app_colors.dart';

/// Marca de Zync: "Z" lima con punto de actividad. Es el mismo trazo que
/// `android/.../ic_zync_mark.xml` (viewport 108) para que el arranque nativo
/// y el de Flutter coincidan.
class ZyncMark extends StatelessWidget {
  const ZyncMark({
    super.key,
    this.size = 64,
    this.color = AppColors.lime,
    this.progress = 1,
  });

  final double size;
  final Color color;

  /// 0..1: fracción del trazo dibujada (para animar la entrada).
  final double progress;

  @override
  Widget build(BuildContext context) => Semantics(
    label: AppStrings.appName,
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: _ZyncMarkPainter(color: color, progress: progress),
    ),
  );
}

class _ZyncMarkPainter extends CustomPainter {
  _ZyncMarkPainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    // El trazo ocupa 30..78 del viewport 108 → se reescala al tamaño dado.
    final s = size.width / 48;
    Offset p(double x, double y) => Offset((x - 30) * s, (y - 30) * s);

    final path = Path()
      ..moveTo(p(38, 40).dx, p(38, 40).dy)
      ..lineTo(p(68, 40).dx, p(68, 40).dy)
      ..lineTo(p(40, 68).dx, p(40, 68).dy)
      ..lineTo(p(70, 68).dx, p(70, 68).dy);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final t = progress.clamp(0.0, 1.0);
    if (t >= 1) {
      canvas.drawPath(path, stroke);
    } else if (t > 0) {
      for (final metric in path.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * t), stroke);
      }
    }
    // El punto aparece al final del trazo.
    final dotT = ((t - 0.75) / 0.25).clamp(0.0, 1.0);
    if (dotT > 0) {
      canvas.drawCircle(p(76, 34), 4.5 * s * dotT, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ZyncMarkPainter old) =>
      old.progress != progress || old.color != color;
}

/// Logotipo completo: marca + nombre.
class ZyncLogo extends StatelessWidget {
  const ZyncLogo({super.key, this.markSize = 40});

  final double markSize;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ZyncMark(size: markSize),
      SizedBox(width: markSize * 0.3),
      Text(
        AppStrings.appName.toLowerCase(),
        style: TextStyle(
          fontSize: markSize * 0.8,
          fontWeight: FontWeight.w700,
          letterSpacing: -markSize * 0.03,
          color: AppColors.white,
          height: 1,
        ),
      ),
    ],
  );
}
