import '../../../core/errors/result.dart';

/// Datos que se guardan en `users/{uid}/devices/{deviceId}` para que las
/// Cloud Functions sepan a qué tokens enviar.
class DeviceRegistration {
  const DeviceRegistration({
    required this.deviceId,
    required this.platform,
    required this.model,
    required this.appVersion,
    required this.fid,
  });

  static const maxModelLength = 200;

  final String deviceId;
  final String platform;
  final String model;
  final String appVersion;

  /// Firebase Installation ID: destino de los push.
  final String fid;
}

abstract interface class DeviceRepository {
  /// Crea o actualiza el dispositivo (token y última actividad).
  Future<Result<void>> register(String uid, DeviceRegistration device);

  Future<Result<void>> remove(String uid, String deviceId);
}
