/// Estado del motor de reproducción.
class EngineState {
  const EngineState({required this.playing, required this.completed});

  final bool playing;
  final bool completed;
}

/// Reproductor de audio (abstracto para poder probarlo sin plataforma).
abstract interface class AudioEngine {
  /// Carga el audio y devuelve su duración si se conoce.
  Future<Duration?> load(String url);

  /// No espera a que termine la reproducción.
  Future<void> play();

  Future<void> pause();

  Future<void> seek(Duration position);

  Future<void> setSpeed(double speed);

  Stream<Duration> get positions;

  Stream<EngineState> get states;

  Future<void> dispose();
}
