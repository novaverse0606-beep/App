import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_labels.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../profile/application/profile_providers.dart';
import '../application/story_providers.dart';
import '../domain/story.dart';
import 'widgets/story_style.dart';

/// Reacciones rápidas a una historia.
const storyReactions = ['❤️', '😂', '😮', '😢', '👏', '🔥'];

/// Visor a pantalla completa. Empieza en [authorId] y sigue con los
/// demás autores del feed. Toque a la izquierda/derecha: anterior/siguiente;
/// mantener: pausa; deslizar hacia abajo: cerrar.
class StoryViewerScreen extends ConsumerStatefulWidget {
  const StoryViewerScreen({super.key, required this.authorId});

  final String authorId;

  @override
  ConsumerState<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends ConsumerState<StoryViewerScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress;
  final _reply = TextEditingController();
  final _replyFocus = FocusNode();

  /// Autores en el orden en que se verán (fijado al abrir).
  List<AuthorStories> _groups = const [];
  int _group = 0;
  int _index = 0;
  bool _mediaReady = false;
  bool _held = false;
  bool _sending = false;
  double _dragY = 0;

  Story? get _story => _groups.isEmpty ? null : _groups[_group].stories[_index];

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    _replyFocus.addListener(_syncPlayback);
    _reply.addListener(() => setState(() {}));
    _groups = _initialGroups();
    if (_groups.isNotEmpty) {
      final seen = ref.read(seenStoriesProvider);
      _index = _groups.first.firstUnseenIndex(seen);
      WidgetsBinding.instance.addPostFrameCallback((_) => _startStory());
    }
  }

  List<AuthorStories> _initialGroups() {
    final me = ref.read(currentUidProvider);
    final feed = ref.read(storyFeedProvider).value;
    if (widget.authorId == me) {
      return [?ref.read(userStoriesProvider(me))];
    }
    final others = feed?.others ?? const <AuthorStories>[];
    final i = others.indexWhere((g) => g.authorId == widget.authorId);
    if (i >= 0) return others.sublist(i);
    // Historias públicas abiertas desde un perfil.
    return [?ref.read(userStoriesProvider(widget.authorId))];
  }

  @override
  void dispose() {
    _progress.dispose();
    _reply.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  Duration _durationOf(Story s) {
    if (s.type == StoryType.image) return const Duration(seconds: 6);
    final extra = ((s.text?.length ?? 0) / 40).floor();
    return Duration(seconds: (5 + extra).clamp(5, 12));
  }

  void _startStory() {
    final story = _story;
    if (story == null || !mounted) return;
    _progress
      ..stop()
      ..duration = _durationOf(story)
      ..value = 0;
    _mediaReady = story.type == StoryType.text;
    unawaited(ref.read(storyControllerProvider.notifier).markViewed(story));
    setState(() {});
    _syncPlayback();
  }

  bool get _paused =>
      _held || _replyFocus.hasFocus || _reply.text.isNotEmpty || _sending;

  void _syncPlayback() {
    if (!mounted) return;
    if (_mediaReady && !_paused) {
      if (!_progress.isAnimating) unawaited(_progress.forward());
    } else {
      _progress.stop();
    }
  }

  void _onMediaReady() {
    if (_mediaReady) return;
    _mediaReady = true;
    _syncPlayback();
  }

  void _next() {
    final group = _groups[_group];
    if (_index + 1 < group.stories.length) {
      _index++;
    } else if (_group + 1 < _groups.length) {
      _group++;
      _index = _groups[_group].firstUnseenIndex(ref.read(seenStoriesProvider));
    } else {
      _close();
      return;
    }
    _startStory();
  }

  void _previous() {
    if (_index > 0) {
      _index--;
    } else if (_group > 0) {
      _group--;
      _index = _groups[_group].stories.length - 1;
    } else {
      _progress.value = 0;
      _syncPlayback();
      return;
    }
    _startStory();
  }

  void _close() {
    if (mounted && context.canPop()) context.pop();
  }

  Future<void> _sendReply([String? emoji]) async {
    final story = _story;
    if (story == null) return;
    final text = emoji ?? _reply.text;
    if (text.trim().isEmpty) return;
    setState(() => _sending = true);
    _syncPlayback();
    final controller = ref.read(storyControllerProvider.notifier);
    final Result<void> result = emoji == null
        ? await controller.reply(story, text)
        : await controller.react(story, emoji);
    if (!mounted) return;
    setState(() => _sending = false);
    switch (result) {
      case Ok():
        _reply.clear();
        _replyFocus.unfocus();
        context.showSnack(
          emoji == null ? 'Respuesta enviada' : 'Reacción enviada',
        );
      case Err(:final failure):
        context.showFailure(failure);
    }
    _syncPlayback();
  }

  Future<void> _delete(Story story) async {
    _progress.stop();
    final ok = await showConfirmDialog(
      context,
      title: 'Eliminar historia',
      message: 'Se borrará para todos.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!mounted) return;
    if (!ok) {
      _syncPlayback();
      return;
    }
    final result = await ref
        .read(storyControllerProvider.notifier)
        .delete(story);
    if (!mounted) return;
    switch (result) {
      case Ok():
        context.showSnack('Historia eliminada');
        final group = _groups[_group];
        final remaining = [...group.stories]..removeAt(_index);
        if (remaining.isEmpty) {
          _close();
          return;
        }
        _groups = [..._groups]
          ..[_group] = AuthorStories(group.authorId, remaining);
        if (_index >= remaining.length) _index = remaining.length - 1;
        _startStory();
      case Err(:final failure):
        context.showFailure(failure);
        _syncPlayback();
    }
  }

  Future<void> _showViewers(Story story) async {
    _held = true;
    _syncPlayback();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _ViewersSheet(storyId: story.id),
    );
    _held = false;
    _syncPlayback();
  }

  @override
  Widget build(BuildContext context) {
    final story = _story;
    if (story == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.amp_stories_outlined,
          title: 'Historia no disponible',
          message: 'Puede que haya expirado o que la hayan eliminado.',
        ),
      );
    }
    final me = ref.watch(currentUidProvider);
    final mine = story.authorId == me;
    final group = _groups[_group];
    return Scaffold(
      backgroundColor: AppColors.black,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final width = context.size?.width ?? 1;
                  if (_replyFocus.hasFocus) {
                    _replyFocus.unfocus();
                  } else if (d.localPosition.dx < width / 3) {
                    _previous();
                  } else {
                    _next();
                  }
                },
                onLongPressStart: (_) {
                  _held = true;
                  _syncPlayback();
                },
                onLongPressEnd: (_) {
                  _held = false;
                  _syncPlayback();
                },
                onVerticalDragUpdate: (d) => setState(
                  () => _dragY = (_dragY + d.delta.dy).clamp(0, 400),
                ),
                onVerticalDragEnd: (_) {
                  if (_dragY > 120) {
                    _close();
                  } else {
                    setState(() => _dragY = 0);
                  }
                },
                child: Transform.translate(
                  offset: Offset(0, _dragY),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _StoryContent(
                        key: ValueKey(story.id),
                        story: story,
                        onReady: _onMediaReady,
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: _TopBar(
                          group: group,
                          index: _index,
                          progress: _progress,
                          story: story,
                          onClose: _close,
                          onDelete: mine ? () => _delete(story) : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (mine)
              _OwnFooter(story: story, onViewers: () => _showViewers(story))
            else
              _ReplyBar(
                controller: _reply,
                focusNode: _replyFocus,
                authorId: story.authorId,
                sending: _sending,
                onSend: _sendReply,
                onReact: _sendReply,
              ),
          ],
        ),
      ),
    );
  }
}

class _StoryContent extends StatelessWidget {
  const _StoryContent({super.key, required this.story, required this.onReady});

  final Story story;
  final VoidCallback onReady;

  @override
  Widget build(BuildContext context) {
    if (story.type == StoryType.text) {
      final bg = StoryBackgrounds.resolve(story.backgroundColor);
      final fg = StoryBackgrounds.foreground(bg);
      final text = story.text ?? '';
      return ColoredBox(
        color: bg,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              80,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: storyTextStyle(context, text, fg),
            ),
          ),
        ),
      );
    }
    final caption = story.text;
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: story.mediaUrl ?? '',
          fit: BoxFit.contain,
          imageBuilder: (context, image) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onReady());
            return Image(image: image, fit: BoxFit.contain);
          },
          placeholder: (_, _) =>
              const Center(child: CircularProgressIndicator()),
          errorWidget: (_, _, _) {
            // Si la imagen falla, se muestra el aviso y avanza igualmente.
            WidgetsBinding.instance.addPostFrameCallback((_) => onReady());
            return const Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: AppColors.greyLight,
                size: 48,
              ),
            );
          },
        ),
        if (caption != null && caption.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              color: AppColors.black.withValues(alpha: 0.55),
              child: Text(
                caption,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ),
      ],
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.group,
    required this.index,
    required this.progress,
    required this.story,
    required this.onClose,
    this.onDelete,
  });

  final AuthorStories group;
  final int index;
  final Animation<double> progress;
  final Story story;
  final VoidCallback onClose;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider(group.authorId)).value;
    final me = ref.watch(currentUidProvider);
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.black.withValues(alpha: 0.75),
            AppColors.black.withValues(alpha: 0),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.lg,
        ),
        child: Column(
          children: [
            Row(
              children: [
                for (var i = 0; i < group.stories.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: AppRadius.pill,
                      child: i == index
                          ? AnimatedBuilder(
                              animation: progress,
                              builder: (_, _) => LinearProgressIndicator(
                                value: progress.value,
                                minHeight: 3,
                                color: AppColors.white,
                                backgroundColor: AppColors.white.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            )
                          : LinearProgressIndicator(
                              value: i < index ? 1 : 0,
                              minHeight: 3,
                              color: AppColors.white,
                              backgroundColor: AppColors.white.withValues(
                                alpha: 0.3,
                              ),
                            ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                UserAvatar(
                  initials: user?.initials ?? '',
                  photoUrl: user?.photoUrl,
                  size: 36,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.authorId == me
                            ? 'Tu historia'
                            : (user?.displayName ?? '…'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall!.copyWith(
                          shadows: const [
                            Shadow(color: AppColors.black, blurRadius: 4),
                          ],
                        ),
                      ),
                      Text(
                        [
                          DateLabels.ago(story.publishedAt, DateTime.now()),
                          if (story.audience == StoryAudience.everyone)
                            'Pública',
                        ].join(' · '),
                        // Legible también sobre fondos claros (lima, blanco).
                        style: text.labelSmall!.copyWith(
                          color: AppColors.white.withValues(alpha: 0.85),
                          shadows: const [
                            Shadow(color: AppColors.black, blurRadius: 4),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'Eliminar historia',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: onDelete,
                  ),
                IconButton(
                  tooltip: 'Cerrar',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: onClose,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReplyBar extends ConsumerWidget {
  const _ReplyBar({
    required this.controller,
    required this.focusNode,
    required this.authorId,
    required this.sending,
    required this.onSend,
    required this.onReact,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String authorId;
  final bool sending;
  final VoidCallback onSend;
  final ValueChanged<String> onReact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(userProvider(authorId)).value?.displayName;
    final hasText = controller.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!hasText)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final e in storyReactions)
                  Semantics(
                    button: true,
                    label: 'Reaccionar con $e',
                    child: InkResponse(
                      onTap: sending ? null : () => onReact(e),
                      radius: 24,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        child: Text(e, style: const TextStyle(fontSize: 26)),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: !sending,
                  maxLength: 4000,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Responder a ${name ?? '…'}',
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              IconButton.filled(
                tooltip: 'Enviar respuesta',
                onPressed: hasText && !sending ? onSend : null,
                icon: sending
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OwnFooter extends ConsumerWidget {
  const _OwnFooter({required this.story, required this.onViewers});

  final Story story;
  final VoidCallback onViewers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewers = ref.watch(storyViewersProvider(story.id)).value;
    final n = viewers?.length;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: TextButton.icon(
        onPressed: onViewers,
        style: TextButton.styleFrom(foregroundColor: AppColors.white),
        icon: const Icon(Icons.visibility_outlined),
        label: Text(
          n == null
              ? 'Visualizaciones'
              : '$n ${n == 1 ? 'visualización' : 'visualizaciones'}',
        ),
      ),
    );
  }
}

class _ViewersSheet extends ConsumerWidget {
  const _ViewersSheet({required this.storyId});

  final String storyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewers = ref.watch(storyViewersProvider(storyId));
    final text = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      maxChildSize: 0.9,
      builder: (context, scroll) => viewers.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorState(
          message: 'No se pudieron cargar las visualizaciones.',
          onRetry: () => ref.invalidate(storyViewersProvider(storyId)),
        ),
        data: (list) => list.isEmpty
            ? const EmptyState(
                icon: Icons.visibility_off_outlined,
                title: 'Nadie la ha visto aún',
              )
            : ListView(
                controller: scroll,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      'Vista por ${list.length}',
                      style: text.titleMedium,
                    ),
                  ),
                  for (final v in list) _ViewerTile(view: v),
                ],
              ),
      ),
    );
  }
}

class _ViewerTile extends ConsumerWidget {
  const _ViewerTile({required this.view});

  final StoryView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider(view.viewerId)).value;
    final at = view.viewedAt;
    return ListTile(
      leading: UserAvatar(
        initials: user?.initials ?? '',
        photoUrl: user?.photoUrl,
        size: 44,
      ),
      title: Text(user?.displayName ?? '…'),
      subtitle: at == null
          ? null
          : Text(
              DateLabels.ago(at, DateTime.now()),
              style: const TextStyle(color: AppColors.greyLight),
            ),
      trailing: view.reaction == null
          ? null
          : Text(view.reaction!, style: const TextStyle(fontSize: 22)),
    );
  }
}
