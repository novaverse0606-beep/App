enum StoryType { image, text }

enum StoryAudience { contacts, everyone }

/// Historia temporal (`stories/{id}`), expira a las 24 h.
class Story {
  const Story({
    required this.id,
    required this.authorId,
    required this.type,
    required this.expiresAt,
    this.mediaUrl,
    this.text,
    this.backgroundColor,
    this.audience = StoryAudience.contacts,
    this.createdAt,
  });

  final String id;
  final String authorId;
  final StoryType type;
  final String? mediaUrl;
  final String? text;

  /// Color ARGB de fondo para historias de texto.
  final int? backgroundColor;
  final StoryAudience audience;
  final DateTime? createdAt;
  final DateTime expiresAt;

  bool isActiveAt(DateTime now) => expiresAt.isAfter(now);
}

/// Visualización (y reacción opcional) de una historia.
class StoryView {
  const StoryView({required this.viewerId, this.viewedAt, this.reaction});

  final String viewerId;
  final DateTime? viewedAt;
  final String? reaction;
}
