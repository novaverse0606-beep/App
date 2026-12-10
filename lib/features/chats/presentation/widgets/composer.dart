import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_constants.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/application/session.dart';
import '../../application/attachment_picker.dart';
import '../../application/chat_controller.dart';
import '../../domain/message.dart';
import '../attachment_preview_screen.dart';
import 'message_bubble.dart';
import '../../../voice/application/voice_recording.dart';
import '../../../voice/presentation/record_button.dart';
import '../../../voice/presentation/recording_strip.dart';

enum _AttachKind { gallery, camera, document }

/// Barra inferior para escribir, responder, editar y adjuntar.
class Composer extends ConsumerStatefulWidget {
  const Composer({super.key, required this.chatId});

  final String chatId;

  @override
  ConsumerState<Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  ChatController get _controller =>
      ref.read(chatControllerProvider(widget.chatId).notifier);

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final value = _text.text;
    if (value.trim().isEmpty) return;
    _text.clear();
    final result = await _controller.sendText(value);
    if (result case Err(:final failure) when mounted) {
      // Se devuelve el texto para no perderlo.
      if (_text.text.isEmpty) _text.text = value;
      context.showFailure(failure);
    }
  }

  Future<void> _sendRecording() async {
    final result = await ref
        .read(voiceRecordingProvider(widget.chatId).notifier)
        .finish();
    if (!mounted) return;
    switch (result) {
      case TooShort():
        context.showSnack('La nota de voz es demasiado corta.');
      case Sent(result: Err(:final failure)):
        context.showFailure(failure);
      case Sent():
        break;
    }
  }

  Future<void> _attach() async {
    final kind = await showActionSheet<_AttachKind>(
      context,
      title: 'Adjuntar',
      actions: const [
        SheetAction(
          value: _AttachKind.gallery,
          label: 'Foto de la galería',
          icon: Icons.photo_library_outlined,
        ),
        SheetAction(
          value: _AttachKind.camera,
          label: 'Cámara',
          icon: Icons.photo_camera_outlined,
        ),
        SheetAction(
          value: _AttachKind.document,
          label: 'Documento',
          icon: Icons.insert_drive_file_outlined,
        ),
      ],
    );
    if (kind == null || !mounted) return;
    final picker = ref.read(attachmentPickerProvider);
    final PickedAttachment? picked;
    try {
      picked = kind == _AttachKind.document
          ? await picker.pickDocument()
          : await picker.pickImage(fromCamera: kind == _AttachKind.camera);
    } on PlatformException {
      if (mounted) {
        context.showSnack(
          'No se pudo abrir el selector. Revisa los permisos de la app.',
          isError: true,
        );
      }
      return;
    }
    if (picked == null || !mounted) return;

    String? caption;
    if (picked.isImage) {
      // Vista previa con pie de foto antes de enviar.
      final confirmed = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => AttachmentPreviewScreen(
            file: picked!.file,
            initialCaption: _text.text,
          ),
        ),
      );
      if (confirmed == null || !mounted) return;
      caption = confirmed;
      _text.clear();
    }
    final result = await _controller.sendAttachment(picked, caption: caption);
    if (result case Err(:final failure) when mounted) {
      context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatControllerProvider(widget.chatId));
    final uid = ref.watch(currentUidProvider);
    ref.listen(chatControllerProvider(widget.chatId).select((s) => s.editing), (
      previous,
      editing,
    ) {
      if (editing != null && editing != previous) {
        _text.text = editing.text ?? '';
        _text.selection = TextSelection.collapsed(offset: _text.text.length);
        _focus.requestFocus();
      } else if (editing == null && previous != null) {
        _text.clear();
      }
    });
    ref.listen(chatControllerProvider(widget.chatId).select((s) => s.replyTo), (
      _,
      reply,
    ) {
      if (reply != null) _focus.requestFocus();
    });

    final editing = state.editing;
    final reply = state.replyTo;
    final recording = ref.watch(voiceRecordingProvider(widget.chatId));
    return Material(
      color: AppColors.blackSecondary,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (editing != null || reply != null)
              _ComposeBanner(
                editing: editing,
                reply: reply,
                myUid: uid,
                onClose: _controller.cancelCompose,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xs,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: recording.active
                        ? RecordingStrip(chatId: widget.chatId)
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (editing == null)
                                IconButton(
                                  tooltip: 'Adjuntar',
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                  ),
                                  color: AppColors.greyLight,
                                  onPressed: _attach,
                                )
                              else
                                const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: TextField(
                                  controller: _text,
                                  focusNode: _focus,
                                  minLines: 1,
                                  maxLines: 6,
                                  maxLength: AppLimits.messageMaxLength,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  keyboardType: TextInputType.multiline,
                                  onChanged: _controller.onTextChanged,
                                  decoration: const InputDecoration(
                                    hintText: 'Mensaje',
                                    counterText: '',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: AppSpacing.lg,
                                      vertical: AppSpacing.md,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: AppRadius.xlAll,
                                      borderSide: BorderSide.none,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: AppRadius.xlAll,
                                      borderSide: BorderSide.none,
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: AppRadius.xlAll,
                                      borderSide: BorderSide(
                                        color: AppColors.greyMid,
                                        width: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ValueListenableBuilder(
                    valueListenable: _text,
                    builder: (context, value, _) {
                      if (recording.active && recording.locked) {
                        return _SendButton(
                          enabled: true,
                          editing: false,
                          onPressed: _sendRecording,
                        );
                      }
                      final hasText = value.text.trim().isNotEmpty;
                      if (hasText || editing != null) {
                        return _SendButton(
                          enabled: hasText,
                          editing: editing != null,
                          onPressed: _send,
                        );
                      }
                      return RecordButton(chatId: widget.chatId);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.enabled,
    required this.editing,
    required this.onPressed,
  });

  final bool enabled;
  final bool editing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: editing ? 'Guardar cambios' : 'Enviar',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppDurations.of(context, AppDurations.fast),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: enabled ? AppColors.lime : AppColors.greyDark,
          shape: BoxShape.circle,
          boxShadow: enabled ? AppGlow.lime(intensity: 0.6) : AppGlow.none,
        ),
        child: IconButton(
          padding: EdgeInsets.zero,
          onPressed: enabled ? onPressed : null,
          icon: Icon(
            editing ? Icons.check_rounded : Icons.send_rounded,
            size: 22,
            color: enabled ? AppColors.onLime : AppColors.greyFaint,
          ),
        ),
      ),
    );
  }
}

class _ComposeBanner extends StatelessWidget {
  const _ComposeBanner({
    required this.editing,
    required this.reply,
    required this.myUid,
    required this.onClose,
  });

  final Message? editing;
  final Message? reply;
  final String myUid;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final Widget body;
    if (editing != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Editando mensaje',
            style: text.labelMedium!.copyWith(color: AppColors.lime),
          ),
          Text(
            editing!.preview,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall,
          ),
        ],
      );
    } else {
      final r = reply!;
      body = ReplyQuote(
        reply: ReplyReference(
          messageId: r.id,
          senderId: r.senderId,
          preview: r.preview,
          type: r.type,
        ),
        myUid: myUid,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.xs,
        0,
      ),
      child: Row(
        children: [
          Icon(
            editing != null ? Icons.edit_rounded : Icons.reply_rounded,
            size: 20,
            color: AppColors.lime,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: body),
          IconButton(
            tooltip: editing != null
                ? 'Cancelar edición'
                : 'Cancelar respuesta',
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
