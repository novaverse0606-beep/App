import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/date_labels.dart';
import '../../auth/application/session.dart';
import '../../profile/application/profile_providers.dart';
import '../domain/chat.dart';
import '../domain/message.dart';
import 'attachment_picker.dart';
import 'chat_providers.dart';

/// Adjunto que se está subiendo (se muestra como burbuja con progreso).
class PendingUpload {
  const PendingUpload({
    required this.id,
    required this.name,
    required this.localFile,
    required this.isImage,
    this.progress = 0,
  });

  final String id;
  final String name;
  final File localFile;
  final bool isImage;
  final double progress;

  PendingUpload withProgress(double value) => PendingUpload(
    id: id,
    name: name,
    localFile: localFile,
    isImage: isImage,
    progress: value,
  );
}

/// Estado del compositor de un chat.
class ComposerState {
  const ComposerState({this.replyTo, this.editing, this.uploads = const []});

  final Message? replyTo;
  final Message? editing;
  final List<PendingUpload> uploads;

  ComposerState copyWith({
    Message? replyTo,
    bool clearReply = false,
    Message? editing,
    bool clearEditing = false,
    List<PendingUpload>? uploads,
  }) => ComposerState(
    replyTo: clearReply ? null : (replyTo ?? this.replyTo),
    editing: clearEditing ? null : (editing ?? this.editing),
    uploads: uploads ?? this.uploads,
  );
}

/// Lógica de una conversación abierta: enviar, editar, adjuntar,
/// indicador de "escribiendo" y confirmaciones de lectura.
class ChatController extends Notifier<ComposerState> {
  ChatController(this.chatId);

  final String chatId;

  /// Cada cuánto se renueva la marca de "escribiendo" mientras se teclea.
  static const typingRefresh = Duration(seconds: 4);

  DateTime? _typingSentAt;
  String? _readMarkKey;
  String? _readMarkedLastId;
  static const _uuid = Uuid();

  String get _uid => ref.read(currentUidProvider);

  @override
  ComposerState build() {
    final chats = ref.read(chatRepositoryProvider);
    final uid = ref.read(currentUidProvider);
    ref.onDispose(() {
      // Al salir del chat se borra la marca de "escribiendo".
      if (_typingSentAt != null) {
        unawaited(chats.setTyping(chatId, uid, typing: false));
      }
    });
    return const ComposerState();
  }

  // ---------- compositor ----------

  void startReply(Message message) =>
      state = state.copyWith(replyTo: message, clearEditing: true);

  void startEdit(Message message) =>
      state = state.copyWith(editing: message, clearReply: true);

  void cancelCompose() =>
      state = state.copyWith(clearReply: true, clearEditing: true);

  /// Llamar en cada cambio de texto: avisa "escribiendo" sin saturar.
  void onTextChanged(String text, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final repo = ref.read(chatRepositoryProvider);
    if (text.trim().isEmpty) {
      if (_typingSentAt != null) {
        _typingSentAt = null;
        unawaited(repo.setTyping(chatId, _uid, typing: false));
      }
      return;
    }
    if (_typingSentAt == null ||
        t.difference(_typingSentAt!) >= typingRefresh) {
      _typingSentAt = t;
      unawaited(repo.setTyping(chatId, _uid, typing: true));
    }
  }

  ReplyReference? _replyRef() {
    final r = state.replyTo;
    if (r == null) return null;
    return ReplyReference(
      messageId: r.id,
      senderId: r.senderId,
      preview: r.preview,
      type: r.type,
    );
  }

  /// Envía (o guarda la edición de) un texto. La burbuja aparece al
  /// instante desde la caché local; el `Future` termina al confirmarse.
  Future<Result<void>> sendText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const Result.ok(null);
    if (trimmed.length > AppLimits.messageMaxLength) {
      return const Result.err(
        ValidationFailure(
          'El mensaje es demasiado largo '
          '(máximo ${AppLimits.messageMaxLength} caracteres).',
        ),
      );
    }
    final editing = state.editing;
    final reply = _replyRef();
    state = state.copyWith(clearReply: true, clearEditing: true);
    _typingSentAt = null; // `send` ya borra la marca en el mismo batch.
    final messages = ref.read(messageRepositoryProvider);
    if (editing != null) {
      if (trimmed == editing.text) return const Result.ok(null);
      return messages.edit(chatId, editing.id, trimmed);
    }
    final result = await messages.send(
      _uid,
      OutgoingMessage(
        chatId: chatId,
        type: MessageType.text,
        text: trimmed,
        replyTo: reply,
      ),
    );
    return result.map((_) {});
  }

  /// Sube un adjunto (con progreso visible) y envía el mensaje.
  Future<Result<void>> sendAttachment(
    PickedAttachment picked, {
    String? caption,
  }) async {
    final maxBytes = picked.isImage
        ? AppLimits.imageMaxBytes
        : AppLimits.fileMaxBytes;
    if (picked.sizeBytes > maxBytes) {
      return Result.err(
        ValidationFailure(
          'El archivo supera el máximo de ${formatBytes(maxBytes)}.',
        ),
      );
    }
    final id = _uuid.v4();
    final ext = _extension(picked.name);
    final storagePath = picked.isImage
        ? StoragePaths.chatImage(chatId, '$id$ext')
        : StoragePaths.chatFile(chatId, '$id$ext');
    final reply = _replyRef();
    state = state.copyWith(
      clearReply: true,
      uploads: [
        ...state.uploads,
        PendingUpload(
          id: id,
          name: picked.name,
          localFile: picked.file,
          isImage: picked.isImage,
        ),
      ],
    );

    try {
      final size = picked.isImage ? await _imageSize(picked.file) : null;
      final uploaded = await ref
          .read(mediaRepositoryProvider)
          .upload(
            file: picked.file,
            storagePath: storagePath,
            mimeType: picked.mimeType,
            onProgress: (p) => _setProgress(id, p),
          );
      final file = switch (uploaded) {
        Ok(:final value) => value,
        Err(:final failure) => throw failure,
      };
      if (!ref.mounted) return const Result.ok(null);
      final text = caption?.trim();
      final sent = await ref
          .read(messageRepositoryProvider)
          .send(
            _uid,
            OutgoingMessage(
              chatId: chatId,
              type: picked.isImage ? MessageType.image : MessageType.file,
              text: text == null || text.isEmpty ? null : text,
              replyTo: reply,
              attachment: MessageAttachment(
                url: file.url,
                storagePath: file.storagePath,
                mimeType: picked.mimeType,
                sizeBytes: file.sizeBytes,
                name: picked.name,
                width: size?.$1,
                height: size?.$2,
              ),
            ),
          );
      return sent.map((_) {});
    } on AppFailure catch (f) {
      return Result.err(f);
    } finally {
      if (ref.mounted) {
        state = state.copyWith(
          uploads: [
            for (final u in state.uploads)
              if (u.id != id) u,
          ],
        );
      }
    }
  }

  void _setProgress(String id, double progress) {
    if (!ref.mounted) return;
    state = state.copyWith(
      uploads: [
        for (final u in state.uploads)
          u.id == id ? u.withProgress(progress) : u,
      ],
    );
  }

  static String _extension(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return '';
    final ext = name.substring(dot).toLowerCase();
    return RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(ext) ? ext : '';
  }

  /// Dimensiones para reservar el espacio de la imagen antes de descargarla.
  static Future<(int, int)?> _imageSize(File file) async {
    try {
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      final size = (frame.image.width, frame.image.height);
      frame.image.dispose();
      codec.dispose();
      return size;
    } catch (_) {
      return null;
    }
  }

  // ---------- acciones sobre mensajes ----------

  Future<Result<void>> react(Message message, String emoji) {
    final current = message.reactions[_uid];
    return ref
        .read(messageRepositoryProvider)
        .react(chatId, message.id, _uid, current == emoji ? null : emoji);
  }

  Future<Result<void>> deleteForMe(Message message) =>
      ref.read(messageRepositoryProvider).deleteForMe(chatId, message.id, _uid);

  Future<Result<void>> deleteForEveryone(Message message) =>
      ref.read(messageRepositoryProvider).deleteForEveryone(chatId, message.id);

  Future<Result<void>> setStarred(Message message, {required bool starred}) =>
      ref
          .read(messageRepositoryProvider)
          .setStarred(_uid, message, starred: starred);

  Future<Result<void>> setPinned(Message message, {required bool pinned}) => ref
      .read(chatRepositoryProvider)
      .setPinnedMessage(chatId, message.id, pinned: pinned);

  Future<Result<void>> forward(Message message, List<String> chatIds) =>
      ref.read(messageRepositoryProvider).forward(_uid, message, chatIds);

  /// Marca la conversación como leída si hay algo nuevo de otros.
  /// Evita escrituras repetidas para el mismo estado.
  void markReadIfNeeded(Chat chat) {
    final uid = _uid;
    final last = chat.lastMessage;
    final unread = chat.unreadFor(uid);
    final readAt = chat.memberState[uid]?.readAt;
    final lastAt = chat.lastMessageAt;
    final fromOther = last != null && last.senderId != uid;
    final unseen =
        fromOther &&
        (readAt == null || (lastAt != null && readAt.isBefore(lastAt)));
    if (unread == 0 && !unseen) return;
    // Mientras el servidor no confirma, `readAt` local vale `null`: no se
    // repite la marca del mismo último mensaje.
    if (unread == 0 && last?.id == _readMarkedLastId) return;
    final key = '${last?.id}:$unread';
    if (key == _readMarkKey) return;
    _readMarkKey = key;
    _readMarkedLastId = last?.id;
    unawaited(ref.read(chatRepositoryProvider).markRead(chatId, uid));
  }
}

final chatControllerProvider = NotifierProvider.autoDispose
    .family<ChatController, ComposerState, String>(ChatController.new);
