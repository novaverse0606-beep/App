import 'package:cloud_firestore/cloud_firestore.dart';

/// Conversión segura de valores leídos de Firestore. Los documentos pueden
/// venir incompletos (p. ej. `serverTimestamp` pendiente), así que nunca se
/// asume el tipo.
abstract final class FirestoreRead {
  static DateTime? date(Object? value) => switch (value) {
        Timestamp t => t.toDate(),
        DateTime d => d,
        int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        _ => null,
      };

  static String string(Object? value, [String fallback = '']) =>
      value is String ? value : fallback;

  static String? stringOrNull(Object? value) => value is String ? value : null;

  static bool boolean(Object? value, [bool fallback = false]) =>
      value is bool ? value : fallback;

  static int? integer(Object? value) => value is num ? value.toInt() : null;

  static List<String> stringList(Object? value) =>
      value is List ? value.whereType<String>().toList(growable: false) : const [];

  static Map<String, Object?> map(Object? value) =>
      value is Map ? value.map((k, v) => MapEntry(k.toString(), v)) : const {};

  static Map<String, String> stringMap(Object? value) => {
        for (final e in map(value).entries)
          if (e.value is String) e.key: e.value! as String,
      };

  static Map<String, DateTime> dateMap(Object? value) => {
        for (final e in map(value).entries)
          e.key: ?date(e.value),
      };

  static T enumByName<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.asNameMap()[name] ?? fallback;
}

/// Fecha que se escribe como `serverTimestamp` si es nula.
Object writeDate(DateTime? value) =>
    value == null ? FieldValue.serverTimestamp() : Timestamp.fromDate(value);
