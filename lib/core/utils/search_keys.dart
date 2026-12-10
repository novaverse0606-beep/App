/// Generación de claves de búsqueda para Firestore (sin texto completo).
abstract final class SearchKeys {
  static final _separators = RegExp(r'[^\p{L}\p{N}_.]+', unicode: true);

  /// Normaliza: minúsculas y sin tildes comunes del español.
  static String normalize(String input) {
    const from = 'áàäâéèëêíìïîóòöôúùüûñç';
    const to = 'aaaaeeeeiiiioooouuuunc';
    final lower = input.toLowerCase().trim();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      final i = from.indexOf(char);
      buffer.write(i >= 0 ? to[i] : char);
    }
    return buffer.toString();
  }

  /// Prefijos (desde 1 carácter) de cada palabra de [fields], para
  /// buscar usuarios con `array-contains`. Limitado a [maxPrefixLength].
  static List<String> prefixes(
    Iterable<String> fields, {
    int maxPrefixLength = 15,
  }) {
    final result = <String>{};
    for (final field in fields) {
      for (final word in normalize(field).split(_separators)) {
        for (var i = 1; i <= word.length && i <= maxPrefixLength; i++) {
          result.add(word.substring(0, i));
        }
      }
    }
    return result.toList()..sort();
  }

  /// Palabras únicas (≥ 2 caracteres) de un mensaje para búsqueda exacta.
  static List<String> keywords(String text, {int max = 30}) {
    final words = <String>{};
    for (final word in normalize(text).split(_separators)) {
      if (word.length >= 2) words.add(word);
      if (words.length >= max) break;
    }
    return words.toList();
  }
}
