import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_labels.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../../ai_core/ai_core.dart';
import '../../notifications/application/notification_providers.dart';
import '../../presence/application/presence_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../application/chat_controller.dart';
import '../application/chat_providers.dart';
import '../domain/chat.dart';
import '../domain/delivery_status.dart';
import '../domain/message.dart';
import 'forward_screen.dart';
import 'image_viewer_screen.dart';
import 'widgets/chat_identity.dart';
import 'widgets/composer.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_menu.dart';
import 'widgets/system_message_chip.dart';
import 'widgets/typing_builder.dart';
import 'widgets/upload_bubble.dart';

/// Conversación en tiempo real.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.chatId});

  final String chatId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scroll = ScrollController();
  late final AppLifecycleListener _lifecycle;
  late final OpenChats _openChats;
  bool _showJump = false;
  int _requestedWindow = 0;

  String get _chatId => widget.chatId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _lifecycle = AppLifecycleListener(onResume: _markRead);
    // Sin notificaciones locales de este chat mientras está abierto.
    _openChats = ref.read(openChatsProvider)..opened(_chatId);
  }

  @override
  void dispose() {
    _openChats.closed(_chatId);
    _lifecycle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void _markRead() {
    final chat = ref.read(chatProvider(_chatId)).value;
    final uid = ref.read(currentUidProvider);
    if (chat != null && chat.isMember(uid) && _foreground) {
      ref.read(chatControllerProvider(_chatId).notifier).markReadIfNeeded(chat);
    }
  }

  void _onScroll() {
    final show = _scroll.hasClients && _scroll.offset > 400;
    if (show != _showJump) setState(() => _showJump = show);
    // Lista invertida: `extentAfter` es lo que queda hacia arriba (antiguos).
    if (_scroll.hasClients && _scroll.position.extentAfter < 600) {
      _loadMore();
    }
  }

  void _loadMore() {
    if (!ref.read(hasMoreMessagesProvider(_chatId))) return;
    final window = ref.read(messageWindowProvider(_chatId));
    if (_requestedWindow == window) return;
    _requestedWindow = window;
    ref.read(messageWindowProvider(_chatId).notifier).loadMore();
  }

  void _jumpToBottom() => _scroll.animateTo(
    0,
    duration: AppDurations.of(context, AppDurations.slow),
    curve: AppCurves.emphasized,
  );

  @override
  Widget build(BuildContext context) {
    final chatAsync = ref.watch(chatProvider(_chatId));
    // Mantiene vivo el controlador (marca de "escribiendo", subidas).
    ref.watch(chatControllerProvider(_chatId));
    ref.listen(chatProvider(_chatId), (_, next) {
      if (next.value != null) _markRead();
    });

    return chatAsync.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          message: 'No se pudo abrir la conversación.',
          onRetry: () => ref.invalidate(chatProvider(_chatId)),
        ),
      ),
      data: (chat) {
        final uid = ref.watch(currentUidProvider);
        if (chat == null || (!chat.isMember(uid) && !chat.canJoin(uid))) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Conversación no disponible',
              message: 'Este chat no existe o ya no formas parte de él.',
            ),
          );
        }
        return _buildChat(context, chat, uid);
      },
    );
  }

  Widget _buildChat(BuildContext context, Chat chat, String uid) {
    final identity = ChatIdentity.resolve(ref, chat, uid);
    final canPost = chat.canPost(uid);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Semantics(
          button: true,
          label: chat.isDirect ? 'Ver perfil' : 'Ver información',
          child: InkWell(
            borderRadius: AppRadius.smAll,
            onTap: () => context.push(
              identity.peerUid != null
                  ? AppRoutes.user(identity.peerUid!)
                  : AppRoutes.chatInfo(_chatId),
            ),
            child: _ChatHeader(chat: chat, identity: identity, myUid: uid),
          ),
        ),
        actions: [
          if (chat.isMember(uid)) ...[
            IconButton(
              tooltip: 'Buscar en el chat',
              icon: const Icon(Icons.search_rounded),
              onPressed: () => context.push(AppRoutes.chatSearch(_chatId)),
            ),
            _MuteMenu(chatId: _chatId, myUid: uid),
          ],
        ],
      ),
      body: Column(
        children: [
          if (chat.pinnedMessageIds.isNotEmpty)
            _PinnedBanner(
              chat: chat,
              canPin: _canPin(chat, uid),
              onUnpin: (m) => _run(
                ref
                    .read(chatControllerProvider(_chatId).notifier)
                    .setPinned(m, pinned: false),
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                _MessageList(
                  chat: chat,
                  myUid: uid,
                  controller: _scroll,
                  onLongPress: (m) => _openMenu(chat, m, uid),
                  onOpenAttachment: (m) => _openAttachment(m, identity),
                  onNearTop: _loadMore,
                ),
                Positioned(
                  right: AppSpacing.lg,
                  bottom: AppSpacing.lg,
                  child: AnimatedScale(
                    scale: _showJump ? 1 : 0,
                    duration: AppDurations.of(context, AppDurations.fast),
                    child: FloatingActionButton.small(
                      heroTag: null,
                      tooltip: 'Ir al final',
                      backgroundColor: AppColors.greyMid,
                      foregroundColor: AppColors.white,
                      onPressed: _jumpToBottom,
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (chat.canJoin(uid))
            _JoinBar(chat: chat, myUid: uid)
          else if (canPost)
            Composer(chatId: _chatId)
          else
            const _ReadOnlyBar(),
        ],
      ),
    );
  }

  bool _canPin(Chat chat, String uid) => chat.isDirect || chat.isAdmin(uid);

  Future<void> _run(Future<Result<void>> action, {String? success}) async {
    final result = await action;
    if (!mounted) return;
    switch (result) {
      case Err(:final failure):
        context.showFailure(failure);
      case Ok():
        if (success != null) context.showSnack(success);
    }
  }

  Future<void> _openAttachment(Message m, ChatIdentity identity) async {
    final attachment = m.attachment;
    if (attachment == null) return;
    if (m.type == MessageType.image) {
      final uid = ref.read(currentUidProvider);
      final sender = m.senderId == uid
          ? 'Tú'
          : (ref.read(userProvider(m.senderId)).value?.displayName ??
                identity.title);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ImageViewerScreen(message: m, senderName: sender),
        ),
      );
      return;
    }
    final ok = await launchUrl(
      Uri.parse(attachment.url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      context.showSnack(
        'No hay ninguna app para abrir este archivo.',
        isError: true,
      );
    }
  }

  Future<void> _openMenu(Chat chat, Message m, String uid) async {
    if (m.isPending && m.createdAt == null) {
      context.showSnack('El mensaje aún se está enviando.');
      return;
    }
    final controller = ref.read(chatControllerProvider(_chatId).notifier);
    if (m.deletedForAll) {
      final scope = await showDeleteDialog(
        context,
        canDeleteForEveryone: false,
      );
      if (scope == DeleteScope.forMe) await _run(controller.deleteForMe(m));
      return;
    }
    final starred = ref.read(starredIdsProvider).value?.contains(m.id) ?? false;
    final pinned = chat.pinnedMessageIds.contains(m.id);
    final choice = await showMessageMenu(
      context,
      message: m,
      myUid: uid,
      starred: starred,
      pinned: pinned,
      canPin: _canPin(chat, uid),
      canPost: chat.canPost(uid),
      canTranscribe: ref.read(aiSettingsProvider).value?.canTranscribe ?? false,
    );
    if (choice == null || !mounted) return;
    if (choice.emoji case final emoji?) {
      await _run(controller.react(m, emoji));
      return;
    }
    switch (choice.action!) {
      case MessageAction.reply:
        controller.startReply(m);
      case MessageAction.copy:
        await Clipboard.setData(ClipboardData(text: m.text ?? ''));
        if (mounted) context.showSnack('Mensaje copiado');
      case MessageAction.forward:
        final targets = await Navigator.of(context).push<List<String>>(
          MaterialPageRoute(
            builder: (_) => ForwardScreen(excludeChatId: _chatId),
          ),
        );
        if (targets == null || targets.isEmpty || !mounted) return;
        await _run(
          controller.forward(m, targets),
          success: targets.length == 1
              ? 'Mensaje reenviado'
              : 'Mensaje reenviado a ${targets.length} chats',
        );
      case MessageAction.star:
        await _run(controller.setStarred(m, starred: true));
      case MessageAction.unstar:
        await _run(controller.setStarred(m, starred: false));
      case MessageAction.pin:
        await _run(controller.setPinned(m, pinned: true));
      case MessageAction.unpin:
        await _run(controller.setPinned(m, pinned: false));
      case MessageAction.edit:
        controller.startEdit(m);
      case MessageAction.transcribe:
        final result = await ref
            .read(aiGatewayProvider)
            .transcribe(chatId: _chatId, messageId: m.id);
        if (!mounted) return;
        if (result case Err(:final failure)) context.showFailure(failure);
      case MessageAction.delete:
        final scope = await showDeleteDialog(
          context,
          canDeleteForEveryone: m.senderId == uid || chat.isAdmin(uid),
        );
        if (scope == null) return;
        await _run(
          scope == DeleteScope.forMe
              ? controller.deleteForMe(m)
              : controller.deleteForEveryone(m),
        );
    }
  }
}

class _ChatHeader extends ConsumerWidget {
  const _ChatHeader({
    required this.chat,
    required this.identity,
    required this.myUid,
  });

  final Chat chat;
  final ChatIdentity identity;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final peer = identity.peerUid;
    final presence = peer == null
        ? null
        : ref.watch(presenceProvider(peer)).value;
    return Row(
      children: [
        ChatAvatar(identity: identity, size: 40),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                identity.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium,
              ),
              TypingBuilder(
                chat: chat,
                myUid: myUid,
                builder: (context, typing) {
                  final String? subtitle;
                  var accent = false;
                  if (typing.isNotEmpty) {
                    accent = true;
                    subtitle = chat.isDirect || typing.length > 1
                        ? (typing.length > 1
                              ? '${typing.length} personas escribiendo…'
                              : 'escribiendo…')
                        : '${UserName.of(ref.watch(userProvider(typing.first)).value)} está escribiendo…';
                  } else if (!chat.isDirect) {
                    subtitle =
                        '${chat.members.length} miembro${chat.members.length == 1 ? '' : 's'}';
                  } else if (presence?.online ?? false) {
                    accent = true;
                    subtitle = 'en línea';
                  } else if (presence?.lastSeen case final seen?) {
                    subtitle = DateLabels.lastSeen(seen, DateTime.now());
                  } else {
                    subtitle = null;
                  }
                  if (subtitle == null) return const SizedBox.shrink();
                  return Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall!.copyWith(
                      color: accent ? AppColors.lime : AppColors.greyLight,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MuteMenu extends ConsumerWidget {
  const _MuteMenu({required this.chatId, required this.myUid});

  final String chatId;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(chatSettingsProvider).value?[chatId] ?? ChatSettings.defaults;
    final muted = settings.isMutedAt(DateTime.now());
    return PopupMenuButton<bool>(
      tooltip: 'Más opciones',
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (mute) async {
        final result = await ref
            .read(chatRepositoryProvider)
            .updateChatSettings(
              myUid,
              chatId,
              settings.copyWith(muted: mute, clearMutedUntil: true),
            );
        if (!context.mounted) return;
        switch (result) {
          case Err(:final failure):
            context.showFailure(failure);
          case Ok():
            context.showSnack(
              mute ? 'Chat silenciado' : 'Notificaciones activadas',
            );
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: !muted,
          child: Text(muted ? 'Activar notificaciones' : 'Silenciar'),
        ),
      ],
    );
  }
}

class _PinnedBanner extends ConsumerWidget {
  const _PinnedBanner({
    required this.chat,
    required this.canPin,
    required this.onUnpin,
  });

  final Chat chat;
  final bool canPin;
  final ValueChanged<Message> onUnpin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = chat.pinnedMessageIds.last;
    final message = ref
        .watch(pinnedMessageProvider((chatId: chat.id, messageId: id)))
        .value;
    if (message == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Material(
      color: AppColors.blackSecondary,
      child: InkWell(
        onTap: () => _show(context, message),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Container(width: 3, height: 32, color: AppColors.lime),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chat.pinnedMessageIds.length > 1
                          ? 'Mensajes fijados (${chat.pinnedMessageIds.length})'
                          : 'Mensaje fijado',
                      style: text.labelMedium!.copyWith(color: AppColors.lime),
                    ),
                    Text(
                      message.preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.push_pin_rounded,
                size: 18,
                color: AppColors.greyLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _show(BuildContext context, Message message) async {
    final unpin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mensaje fijado'),
        content: SingleChildScrollView(child: Text(message.preview)),
        actions: [
          if (canPin)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.greyLight),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Desfijar'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
    if (unpin ?? false) onUnpin(message);
  }
}

/// Vista previa de un canal público: unirse para recibirlo en la lista.
class _JoinBar extends ConsumerStatefulWidget {
  const _JoinBar({required this.chat, required this.myUid});

  final Chat chat;
  final String myUid;

  @override
  ConsumerState<_JoinBar> createState() => _JoinBarState();
}

class _JoinBarState extends ConsumerState<_JoinBar> {
  bool _joining = false;

  Future<void> _join() async {
    setState(() => _joining = true);
    final result = await ref
        .read(groupRepositoryProvider)
        .join(widget.myUid, widget.chat);
    if (!mounted) return;
    setState(() => _joining = false);
    switch (result) {
      case Ok():
        context.showSnack('Te uniste al canal');
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: AppButton(
        label: 'Unirse al canal',
        icon: Icons.add_rounded,
        isLoading: _joining,
        onPressed: _join,
      ),
    ),
  );
}

class _ReadOnlyBar extends StatelessWidget {
  const _ReadOnlyBar();

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Text(
        'Solo los administradores pueden publicar en este canal.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall!
            .copyWith(color: AppColors.greyLight),
      ),
    ),
  );
}

/// Elemento de la lista: mensaje, separador de día o subida en curso.
sealed class _Item {
  const _Item();
}

class _MessageItem extends _Item {
  const _MessageItem(this.message, {required this.firstInGroup});
  final Message message;
  final bool firstInGroup;
}

class _DayItem extends _Item {
  const _DayItem(this.day);
  final DateTime day;
}

class _UploadItem extends _Item {
  const _UploadItem(this.upload);
  final PendingUpload upload;
}

/// Construye la lista invertida (índice 0 = lo más reciente).
List<_Item> _buildItems(
  List<Message> messages,
  List<PendingUpload> uploads, {
  required bool hasMore,
}) {
  final now = DateTime.now();
  DateTime at(Message m) => m.createdAt ?? now;
  final items = <_Item>[for (final u in uploads.reversed) _UploadItem(u)];
  for (var i = 0; i < messages.length; i++) {
    final m = messages[i];
    final older = i + 1 < messages.length ? messages[i + 1] : null;
    final newDay = older == null || !DateLabels.sameDay(at(m), at(older));
    final firstInGroup =
        newDay ||
        older.senderId != m.senderId ||
        older.type == MessageType.system ||
        at(m).difference(at(older)) > const Duration(minutes: 5);
    items.add(_MessageItem(m, firstInGroup: firstInGroup));
    if (newDay && (older != null || !hasMore)) items.add(_DayItem(at(m)));
  }
  return items;
}

class _MessageList extends ConsumerWidget {
  const _MessageList({
    required this.chat,
    required this.myUid,
    required this.controller,
    required this.onLongPress,
    required this.onOpenAttachment,
    required this.onNearTop,
  });

  final Chat chat;
  final String myUid;
  final ScrollController controller;
  final ValueChanged<Message> onLongPress;
  final ValueChanged<Message> onOpenAttachment;
  final VoidCallback onNearTop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messagesAsync = ref.watch(messagesProvider(chat.id));
    final uploads = ref.watch(
      chatControllerProvider(chat.id).select((s) => s.uploads),
    );
    final hasMore = ref.watch(hasMoreMessagesProvider(chat.id));
    final starred = ref.watch(starredIdsProvider).value ?? const <String>{};
    final controllerNotifier = ref.read(
      chatControllerProvider(chat.id).notifier,
    );

    return messagesAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorState(
        message: 'No se pudieron cargar los mensajes.',
        onRetry: () => ref.invalidate(messagesProvider(chat.id)),
      ),
      data: (messages) {
        if (messages.isEmpty && uploads.isEmpty) {
          return const EmptyState(
            icon: Icons.waving_hand_outlined,
            title: 'Di hola 👋',
            message: 'Todavía no hay mensajes en esta conversación.',
          );
        }
        final items = _buildItems(messages, uploads, hasMore: hasMore);
        final canPost = chat.canPost(myUid);
        return ListView.builder(
          controller: controller,
          reverse: true,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          itemCount: items.length + (hasMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= items.length) {
              // Fin de lo cargado: pide la siguiente página.
              WidgetsBinding.instance.addPostFrameCallback((_) => onNearTop());
              return const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            return switch (items[index]) {
              _DayItem(:final day) => _DayChip(day: day),
              _UploadItem(:final upload) => UploadBubble(upload: upload),
              _MessageItem(:final message)
                  when message.type == MessageType.system =>
                SystemMessageChip(message: message, chat: chat, myUid: myUid),
              _MessageItem(:final message, :final firstInGroup) =>
                MessageBubble(
                  key: ValueKey(message.id),
                  message: message,
                  myUid: myUid,
                  status: deliveryStatusOf(message, chat),
                  isFirstInGroup: firstInGroup,
                  showSenderName: !chat.isDirect && firstInGroup,
                  starred: starred.contains(message.id),
                  onLongPress: () => onLongPress(message),
                  onReply: canPost
                      ? () => controllerNotifier.startReply(message)
                      : null,
                  onReactionTap: canPost
                      ? (emoji) => controllerNotifier.react(message, emoji)
                      : null,
                  onOpenAttachment: () => onOpenAttachment(message),
                ),
            };
          },
        );
      },
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: const BoxDecoration(
          color: AppColors.greyDark,
          borderRadius: AppRadius.pill,
        ),
        child: Text(
          DateLabels.daySeparator(day, DateTime.now()),
          style: Theme.of(context).textTheme.labelSmall!
              .copyWith(color: AppColors.greyLight),
        ),
      ),
    ),
  );
}
