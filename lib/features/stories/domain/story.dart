import 'dart:io';

enum StoryType { image, text }

/// Quién ve la historia en su pestaña "Historias":
/// - [contacts]: las personas que el autor tiene en contactos al publicar.
/// - [everyone]: además, cualquiera que abra el perfil del autor.
enum StoryAudience { contacts, everyone }

/// Historia temporal (`stories/{id}`), expira a las 24 h.
class Story {
  const Story({
    required this.id,
    required this.authorId,
    required this.type,
    required this.expiresAt,
    this.mediaUrl,
    this.mediaPath,
    this.text,
    this.backgroundColor,
    this.audience = StoryAudience.contacts,
    this.createdAt,
  });

  static const lifetime = Duration(hours: 24);
  static const maxTextLength = 700;

  final String id;
  final String authorId;
  final StoryType type;
  final String? mediaUrl;

  /// Ruta en Storage, para borrar el archivo con la historia.
  final String? mediaPath;

  /// Texto de una historia de texto, o pie de foto.
  final String? text;

  /// Color ARGB de fondo para historias de texto.
  final int? backgroundColor;
  final StoryAudience audience;
  final DateTime? createdAt;
  final DateTime expiresAt;

  bool isActiveAt(DateTime now) => expiresAt.isAfter(now);

  /// Fecha de publicación (la de expiración menos 24 h si aún no llegó la
  /// del servidor).
  DateTime get publishedAt => createdAt ?? expiresAt.subtract(lifetime);

  /// Para respuestas privadas y listas.
  String get preview => switch (type) {
    StoryType.image => '📷 Historia',
    StoryType.text => '💬 ${_short(text ?? '')}',
  };

  static String _short(String value) {
    final oneLine = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return oneLine.length <= 60 ? oneLine : '${oneLine.substring(0, 59)}…';
  }
}

/// Visualización (y reacción opcional) de una historia.
class StoryView {
  const StoryView({required this.viewerId, this.viewedAt, this.reaction});

  final String viewerId;
  final DateTime? viewedAt;
  final String? reaction;
}

/// Historia por publicar.
sealed class StoryDraft {
  const StoryDraft({this.audience = StoryAudience.contacts});

  final StoryAudience audience;
}

class TextStoryDraft extends StoryDraft {
  const TextStoryDraft({
    required this.text,
    required this.backgroundColor,
    super.audience,
  });

  final String text;
  final int backgroundColor;
}

class ImageStoryDraft extends StoryDraft {
  const ImageStoryDraft({required this.image, this.caption, super.audience});

  final File image;
  final String? caption;
}

/// Historias activas de un autor, de la más antigua a la más reciente.
class AuthorStories {
  const AuthorStories(this.authorId, this.stories);

  final String authorId;
  final List<Story> stories;

  Story get latest => stories.last;

  bool allSeen(Set<String> seen) => stories.every((s) => seen.contains(s.id));

  /// Primera historia sin ver (o la primera si ya vio todas).
  int firstUnseenIndex(Set<String> seen) {
    final i = stories.indexWhere((s) => !seen.contains(s.id));
    return i < 0 ? 0 : i;
  }
}

/// Agrupa historias activas por autor. Autores con historias sin ver
/// primero; dentro de cada grupo, los más recientes primero.
List<AuthorStories> groupStories(
  Iterable<Story> stories, {
  required DateTime now,
  Set<String> seen = const {},
}) {
  final byAuthor = <String, List<Story>>{};
  final ids = <String>{};
  for (final s in stories) {
    if (!s.isActiveAt(now) || !ids.add(s.id)) continue;
    byAuthor.putIfAbsent(s.authorId, () => []).add(s);
  }
  final groups = [
    for (final e in byAuthor.entries)
      AuthorStories(
        e.key,
        e.value..sort((a, b) => a.publishedAt.compareTo(b.publishedAt)),
      ),
  ];
  groups.sort((a, b) {
    final seenA = a.allSeen(seen), seenB = b.allSeen(seen);
    if (seenA != seenB) return seenA ? 1 : -1;
    return b.latest.publishedAt.compareTo(a.latest.publishedAt);
  });
  return groups;
}
