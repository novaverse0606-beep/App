import 'dart:math' as math;

/// Utilidades puras para la forma de onda de las notas de voz.
abstract final class Waveform {
  /// Barras guardadas con cada nota de voz (≈ 50 números, pocos bytes).
  static const bars = 50;

  /// Silencio por debajo de este nivel (dBFS). La voz suele estar entre
  /// −45 y 0 dBFS.
  static const floorDb = -50.0;

  /// Altura mínima para que el silencio siga viéndose como una línea.
  static const minLevel = 0.05;

  /// dBFS (−160..0) → 0..1.
  static double normalizeDb(double db) {
    if (db.isNaN || db.isInfinite) return minLevel;
    final v = (db - floorDb) / -floorDb;
    return v.clamp(minLevel, 1.0);
  }

  /// Reduce [samples] a [count] barras (máximo de cada tramo, para que los
  /// picos de voz no se pierdan) redondeadas a 2 decimales.
  static List<double> downsample(List<double> samples, {int count = bars}) {
    if (samples.isEmpty) return List.filled(count, minLevel);
    final result = <double>[];
    for (var i = 0; i < count; i++) {
      final start = (i * samples.length / count).floor();
      final end = math.max(
        start + 1,
        ((i + 1) * samples.length / count).floor(),
      );
      var peak = 0.0;
      for (var j = start; j < end && j < samples.length; j++) {
        peak = math.max(peak, samples[j]);
      }
      result.add((math.max(peak, minLevel) * 100).roundToDouble() / 100);
    }
    return result;
  }

  /// `0:07`, `1:05`, `12:30`.
  static String formatDuration(Duration d) {
    final total = d.inSeconds;
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
