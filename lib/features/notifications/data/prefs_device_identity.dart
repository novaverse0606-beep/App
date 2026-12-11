import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../domain/push_messaging.dart';

/// Temas de push guardados en las preferencias del dispositivo.
class PrefsTopicStore implements TopicStore {
  static const _key = 'zync.pushTopics';

  @override
  Future<Set<String>> load() async =>
      (await SharedPreferencesAsync().getStringList(_key))?.toSet() ?? {};

  @override
  Future<void> save(Set<String> topics) =>
      SharedPreferencesAsync().setStringList(_key, topics.toList()..sort());
}

/// Id aleatorio que se guarda la primera vez y se conserva mientras la app
/// esté instalada. No identifica el hardware.
class PrefsDeviceIdentity implements DeviceIdentity {
  static const _key = 'zync.deviceId';

  String? _cached;

  @override
  Future<String> deviceId() async {
    final cached = _cached;
    if (cached != null) return cached;
    final prefs = SharedPreferencesAsync();
    var id = await prefs.getString(_key);
    if (id == null) {
      id = const Uuid().v4();
      await prefs.setString(_key, id);
    }
    return _cached = id;
  }
}
