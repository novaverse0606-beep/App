import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/utils/clock.dart';
import '../../auth/application/session.dart';
import '../../chats/application/chat_providers.dart';
import '../../chats/domain/message.dart';
import '../../contacts/application/contacts_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../data/firestore_story_repository.dart';
import '../domain/story.dart';
import '../domain/story_repository.dart';

final storyRepositoryProvider = Provider<StoryRepository>(
  (ref) => FirestoreStoryRepository(
    ref.watch(firestoreProvider),
    ref.watch(mediaRepositoryProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Historias de otros visibles para el usuario actual.
final feedStoriesProvider = StreamProvider<List<Story>>((ref) {
  final uid = ref.watch(currentUidProvider);
  final now = ref.read(clockProvider)();
  return ref.watch(storyRepositoryProvider).watchFeed(uid, now);
});

/// Historias propias activas.
final ownStoriesProvider = StreamProvider<List<Story>>((ref) {
  final uid = ref.watch(currentUidProvider);
  final now = ref.read(clockProvider)();
  return ref.watch(storyRepositoryProvider).watchOwn(uid, now);
});

/// Historias públicas de un autor (para su perfil).
final _publicStoriesProvider = StreamProvider.autoDispose
    .family<List<Story>, String>((ref, authorId) {
      final now = ref.read(clockProvider)();
      return ref.watch(storyRepositoryProvider).watchPublicBy(authorId, now);
    });

/// Historias que el usuario ya vio. Se consultan una vez por historia
/// (`stories/{id}/viewers/{uid}`) y se actualizan al verlas.
class SeenStories extends Notifier<Set<String>> {
  final _checked = <String>{};

  @override
  Set<String> build() {
    ref.listen(
      feedStoriesProvider,
      (_, next) => _check(next.value),
      fireImmediately: true,
    );
    return const {};
  }

  Future<void> _check(List<Story>? stories) async {
    if (stories == null) return;
    final uid = ref.read(currentUidProvider);
    final repo = ref.read(storyRepositoryProvider);
    final pending = [
      for (final s in stories)
        if (_checked.add(s.id)) s.id,
    ];
    if (pending.isEmpty) return;
    final results = await Future.wait(
      pending.map((id) => repo.hasViewed(id, uid)),
    );
    if (!ref.mounted) return;
    final seen = {
      for (var i = 0; i < pending.length; i++)
        if (results[i].valueOrNull ?? false) pending[i],
    };
    if (seen.isNotEmpty) state = {...state, ...seen};
  }

  void markSeen(String storyId) {
    _checked.add(storyId);
    if (!state.contains(storyId)) state = {...state, storyId};
  }
}

final seenStoriesProvider = NotifierProvider<SeenStories, Set<String>>(
  SeenStories.new,
);

/// Contenido de la pestaña "Historias".
class StoryFeed {
  const StoryFeed({required this.mine, required this.others});

  final AuthorStories? mine;
  final List<AuthorStories> others;
}

final storyFeedProvider = Provider<AsyncValue<StoryFeed>>((ref) {
  final feed = ref.watch(feedStoriesProvider);
  final own = ref.watch(ownStoriesProvider);
  final seen = ref.watch(seenStoriesProvider);
  final uid = ref.watch(currentUidProvider);
  final now = ref.read(clockProvider)();
  return switch ((feed, own)) {
    (AsyncData(value: final f), AsyncData(value: final o)) => AsyncData(
      StoryFeed(
        mine: groupStories(o, now: now).firstOrNull,
        others: groupStories(
          [
            for (final s in f)
              if (s.authorId != uid) s,
          ],
          now: now,
          seen: seen,
        ),
      ),
    ),
    (AsyncError(:final error, :final stackTrace), _) ||
    (
      _,
      AsyncError(:final error, :final stackTrace),
    ) => AsyncError(error, stackTrace),
    _ => const AsyncLoading(),
  };
});

/// Historias activas de [authorId] que el usuario actual puede ver.
final userStoriesProvider = Provider.autoDispose.family<AuthorStories?, String>(
  (ref, authorId) {
    final uid = ref.watch(currentUidProvider);
    final now = ref.read(clockProvider)();
    final List<Story> stories;
    if (authorId == uid) {
      stories = ref.watch(ownStoriesProvider).value ?? const [];
    } else {
      stories = [
        ...?ref
            .watch(feedStoriesProvider)
            .value
            ?.where((s) => s.authorId == authorId),
        ...?ref.watch(_publicStoriesProvider(authorId)).value,
      ];
    }
    return groupStories(stories, now: now).firstOrNull;
  },
);

/// Acciones sobre historias.
class StoryController extends Notifier<double?> {
  /// Progreso de la publicación en curso (0..1) o `null`.
  @override
  double? build() => null;

  Future<Result<String>> publish(StoryDraft draft) async {
    final uid = ref.read(currentUidProvider);
    final repo = ref.read(storyRepositoryProvider);
    state = 0;
    try {
      final contacts = await ref
          .read(contactsRepositoryProvider)
          .contactIds(uid);
      if (contacts case Err(:final failure)) return Result.err(failure);
      return await repo.publish(
        uid,
        draft,
        viewerIds: contacts.valueOrNull ?? const [],
        onProgress: (p) {
          if (ref.mounted) state = p;
        },
      );
    } finally {
      if (ref.mounted) state = null;
    }
  }

  void _markSeen(Story story) {
    ref.read(seenStoriesProvider.notifier).markSeen(story.id);
  }

  /// Registra la visualización (salvo en historias propias).
  Future<void> markViewed(Story story) async {
    final uid = ref.read(currentUidProvider);
    if (story.authorId == uid) return;
    final already = ref.read(seenStoriesProvider).contains(story.id);
    _markSeen(story);
    if (already) return;
    await ref.read(storyRepositoryProvider).markViewed(story.id, uid);
  }

  /// Responde en privado: mensaje en el chat directo con el autor.
  Future<Result<String>> reply(Story story, String text) async {
    final uid = ref.read(currentUidProvider);
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const Result.ok('');
    final chat = await ref
        .read(chatRepositoryProvider)
        .openDirectChat(uid, story.authorId);
    switch (chat) {
      case Err(:final failure):
        return Result.err(failure);
      case Ok(value: final chatId):
        final sent = await ref
            .read(messageRepositoryProvider)
            .send(
              uid,
              OutgoingMessage(
                chatId: chatId,
                type: MessageType.text,
                text: trimmed,
                replyTo: ReplyReference(
                  messageId: story.id,
                  senderId: story.authorId,
                  preview: story.preview,
                  type: story.type == StoryType.image
                      ? MessageType.image
                      : MessageType.text,
                  storyId: story.id,
                ),
              ),
            );
        return sent.map((_) => chatId);
    }
  }

  /// Reacción: se guarda en la visualización y se envía como respuesta.
  Future<Result<void>> react(Story story, String emoji) async {
    final uid = ref.read(currentUidProvider);
    _markSeen(story);
    final saved = await ref
        .read(storyRepositoryProvider)
        .react(story.id, uid, emoji);
    if (saved case Err(:final failure)) return Result.err(failure);
    return (await reply(story, emoji)).map((_) {});
  }

  Future<Result<void>> delete(Story story) =>
      ref.read(storyRepositoryProvider).delete(story);
}

final storyControllerProvider = NotifierProvider<StoryController, double?>(
  StoryController.new,
);

final storyViewersProvider = StreamProvider.autoDispose
    .family<List<StoryView>, String>(
      (ref, storyId) =>
          ref.watch(storyRepositoryProvider).watchViewers(storyId),
    );
