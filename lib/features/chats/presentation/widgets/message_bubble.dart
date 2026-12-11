import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/date_labels.dart';
import '../../domain/delivery_status.dart';
import '../../domain/message.dart';
import '../../../voice/presentation/voice_message_player.dart';
import 'chat_identity.dart';
import 'delivery_ticks.dart';

/// Burbuja de un mensaje. Propias a la derecha en gris medio; ajenas a la
/// izquierda en gris oscuro. El lima se reserva para acentos (leído,
/// respuestas, reacciones propias) para que el texto siempre sea legible.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.myUid,
    required this.status,
    required this.isFirstInGroup,
    this.showSenderName = false,
    this.starred = false,
    this.highlighted = false,
    this.onLongPress,
    this.onReply,
    this.onReactionTap,
    this.onOpenAttachment,
  });

  final Message message;
  final String myUid;
  final DeliveryStatus status;

  /// Primer mensaje de una racha del mismo remitente (lleva "cola").
  final bool isFirstInGroup;
  final bool showSenderName;
  final bool starred;
  final bool highlighted;
  final VoidCallback? onLongPress;

  /// Deslizar a la derecha para responder.
  final VoidCallback? onReply;
  final ValueChanged<String>? onReactionTap;
  final VoidCallback? onOpenAttachment;

  bool get _mine => message.senderId == myUid;

  @override
  Widget build(BuildContext context) {
    final maxWidth = (MediaQuery.sizeOf(context).width * 0.78).clamp(
      200.0,
      520.0,
    );
    const r = Radius.circular(AppRadius.lg);
    const tail = Radius.circular(4);
    final radius = BorderRadius.only(
      topLeft: !_mine && isFirstInGroup ? tail : r,
      topRight: _mine && isFirstInGroup ? tail : r,
      bottomLeft: r,
      bottomRight: r,
    );

    Widget bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Material(
        color: _mine ? AppColors.greyMid : AppColors.greyDark,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: highlighted
              ? const BorderSide(color: AppColors.lime, width: 1.2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onLongPress: onLongPress,
          // Las notas de voz tienen su propio reproductor.
          onTap:
              message.attachment != null &&
                  !message.deletedForAll &&
                  message.type != MessageType.voice
              ? onOpenAttachment
              : null,
          child: _BubbleContent(
            message: message,
            mine: _mine,
            myUid: myUid,
            status: status,
            starred: starred,
            showSenderName: showSenderName,
          ),
        ),
      ),
    );

    if (onReply != null && !message.deletedForAll) {
      bubble = _SwipeToReply(onReply: onReply!, child: bubble);
    }

    return Padding(
      padding: EdgeInsets.only(
        top: isFirstInGroup ? AppSpacing.sm : AppSpacing.xxs,
        left: AppSpacing.md,
        right: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: _mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          bubble,
          if (message.reactions.isNotEmpty && !message.deletedForAll)
            _Reactions(message: message, myUid: myUid, onTap: onReactionTap),
        ],
      ),
    );
  }
}

class _BubbleContent extends StatelessWidget {
  const _BubbleContent({
    required this.message,
    required this.mine,
    required this.myUid,
    required this.status,
    required this.starred,
    required this.showSenderName,
  });

  final Message message;
  final bool mine;
  final String myUid;
  final DeliveryStatus status;
  final bool starred;
  final bool showSenderName;

  /// Ancho aproximado de hora + "editado" + estrella + checks.
  double _metaWidth() =>
      34 +
      (mine && !message.deletedForAll ? 18 : 0) +
      (message.isEdited ? 48 : 0) +
      (starred ? 14 : 0);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final meta = _Meta(
      message: message,
      mine: mine,
      status: status,
      starred: starred,
    );

    if (message.deletedForAll) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            const Icon(
              Icons.block_rounded,
              size: 16,
              color: AppColors.greyFaint,
            ),
            Text(
              mine ? 'Eliminaste este mensaje' : 'Se eliminó este mensaje',
              style: text.bodyMedium!.copyWith(
                color: AppColors.greyLight,
                fontStyle: FontStyle.italic,
              ),
            ),
            meta,
          ],
        ),
      );
    }

    final attachment = message.attachment;
    final caption = message.text;
    final children = <Widget>[
      if (showSenderName && !mine)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            0,
          ),
          child: UserName(
            message.senderId,
            style: text.labelMedium!.copyWith(color: AppColors.lime),
          ),
        ),
      if (message.forwardedFrom != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            0,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.shortcut_rounded,
                size: 14,
                color: AppColors.greyLight,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Reenviado',
                style: text.labelSmall!.copyWith(
                  color: AppColors.greyLight,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      if (message.replyTo != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.xs,
            0,
          ),
          child: ReplyQuote(reply: message.replyTo!, myUid: myUid),
        ),
      if (attachment != null && message.type == MessageType.image)
        Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: _ImageAttachment(attachment: attachment, heroTag: message.id),
        ),
      if (attachment != null && message.type == MessageType.file)
        _FileAttachment(attachment: attachment),
      if (attachment != null && message.type == MessageType.voice)
        VoiceMessagePlayer(message: message),
      if (message.type == MessageType.voice && message.transcript != null)
        _TranscriptView(transcript: message.transcript!, mine: mine),
    ];

    final hasText =
        caption != null &&
        caption.isNotEmpty &&
        message.type != MessageType.voice;
    if (hasText) {
      // La hora "flota" al final del texto, como en los mensajeros nativos.
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          // Texto a la izquierda con un hueco invisible al final del que
          // ocupa la hora: si cabe en la última línea, la hora se coloca
          // allí; si no, el texto pasa a otra línea.
          child: Stack(
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    // Se copia desde el menú del mensaje (mantener pulsado).
                    TextSpan(text: caption),
                    WidgetSpan(
                      child: SizedBox(
                        width: _metaWidth() + AppSpacing.sm,
                        height: 14,
                      ),
                    ),
                  ],
                ),
                style: text.bodyLarge!.copyWith(height: 1.35),
              ),
              Positioned(right: 0, bottom: -2, child: meta),
            ],
          ),
        ),
      );
    } else {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.sm,
            AppSpacing.xs,
          ),
          child: meta,
        ),
      );
    }

    return IntrinsicWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in children.take(children.length - 1)) c,
          Align(alignment: Alignment.centerRight, child: children.last),
        ],
      ),
    );
  }
}

/// Hora, "editado", estrella y estado de entrega.
/// Transcripción de una nota de voz (AI_CORE), bajo el reproductor.
class _TranscriptView extends StatelessWidget {
  const _TranscriptView({required this.transcript, required this.mine});

  final Transcript transcript;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final color = mine ? AppColors.onLime : AppColors.white;
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: color.withValues(alpha: 0.85));
    final child = switch (transcript.status) {
      TranscriptStatus.pending => Text('Transcribiendo…', style: style),
      TranscriptStatus.failed => Text(
        'No se pudo transcribir',
        style: style?.copyWith(fontStyle: FontStyle.italic),
      ),
      TranscriptStatus.done => SelectableText(
        transcript.text ?? '',
        style: style?.copyWith(color: color),
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.subtitles_outlined, size: 14, color: style?.color),
          const SizedBox(width: AppSpacing.xs),
          Flexible(child: child),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({
    required this.message,
    required this.mine,
    required this.status,
    required this.starred,
  });

  final Message message;
  final bool mine;
  final DeliveryStatus status;
  final bool starred;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall!
        .copyWith(color: AppColors.greyLight, fontSize: 11);
    final at = message.createdAt;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (starred) ...[
            const Icon(
              Icons.star_rounded,
              size: 12,
              color: AppColors.greyLight,
            ),
            const SizedBox(width: 2),
          ],
          if (message.isEdited && !message.deletedForAll) ...[
            Text('editado', style: style),
            const SizedBox(width: AppSpacing.xs),
          ],
          if (at != null) Text(DateLabels.time(at), style: style),
          if (mine && !message.deletedForAll) ...[
            const SizedBox(width: 3),
            DeliveryTicks(status: status, size: 15),
          ],
        ],
      ),
    );
  }
}

/// Cita del mensaje al que se responde (en la burbuja y en el compositor).
class ReplyQuote extends StatelessWidget {
  const ReplyQuote({super.key, required this.reply, required this.myUid});

  final ReplyReference reply;
  final String myUid;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.blackSecondary,
        borderRadius: AppRadius.smAll,
        border: Border(left: BorderSide(color: AppColors.lime, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          UserName(
            reply.senderId,
            myUid: myUid,
            style: text.labelMedium!.copyWith(color: AppColors.lime),
          ),
          const SizedBox(height: 2),
          Text(
            reply.preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall!.copyWith(color: AppColors.greyLight),
          ),
        ],
      ),
    );
  }
}

class _ImageAttachment extends StatelessWidget {
  const _ImageAttachment({required this.attachment, required this.heroTag});

  final MessageAttachment attachment;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    final w = attachment.width;
    final h = attachment.height;
    // Reserva el espacio exacto para que la lista no "salte" al cargar.
    final ratio = (w != null && h != null && w > 0 && h > 0)
        ? (w / h).clamp(0.6, 1.8)
        : 4 / 3;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: AppRadius.mdAll,
      child: AspectRatio(
        aspectRatio: ratio,
        child: Hero(
          tag: heroTag,
          child: CachedNetworkImage(
            imageUrl: attachment.url,
            fit: BoxFit.cover,
            memCacheWidth: (320 * dpr).round(),
            placeholder: (_, _) => const ColoredBox(
              color: AppColors.blackSecondary,
              child: Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            errorWidget: (_, _, _) => const ColoredBox(
              color: AppColors.blackSecondary,
              child: Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: AppColors.greyLight,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FileAttachment extends StatelessWidget {
  const _FileAttachment({required this.attachment});

  final MessageAttachment attachment;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
        0,
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: const BoxDecoration(
          color: AppColors.blackSecondary,
          borderRadius: AppRadius.smAll,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.limeSoft,
                borderRadius: AppRadius.smAll,
              ),
              child: Icon(fileIcon(attachment.mimeType), color: AppColors.lime),
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.name ?? 'Archivo',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium!.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    formatBytes(attachment.sizeBytes),
                    style: text.labelSmall!.copyWith(
                      color: AppColors.greyLight,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            const Icon(
              Icons.open_in_new_rounded,
              size: 18,
              color: AppColors.greyLight,
            ),
          ],
        ),
      ),
    );
  }
}

IconData fileIcon(String mimeType) {
  if (mimeType == 'application/pdf') return Icons.picture_as_pdf_outlined;
  if (mimeType.startsWith('image/')) return Icons.image_outlined;
  if (mimeType.startsWith('audio/')) return Icons.audio_file_outlined;
  if (mimeType.startsWith('video/')) return Icons.video_file_outlined;
  if (mimeType.contains('zip')) return Icons.folder_zip_outlined;
  if (mimeType.contains('sheet') || mimeType.contains('excel')) {
    return Icons.table_chart_outlined;
  }
  return Icons.description_outlined;
}

class _Reactions extends StatelessWidget {
  const _Reactions({required this.message, required this.myUid, this.onTap});

  final Message message;
  final String myUid;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final mineEmoji = message.reactions[myUid];
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxs),
      child: Wrap(
        spacing: AppSpacing.xs,
        children: [
          for (final e in message.reactionSummary)
            Semantics(
              button: true,
              label: '${e.key} ${e.value}',
              child: InkWell(
                borderRadius: AppRadius.pill,
                onTap: onTap == null ? null : () => onTap!(e.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: e.key == mineEmoji
                        ? AppColors.limeSoft
                        : AppColors.greyDark,
                    borderRadius: AppRadius.pill,
                    border: Border.all(
                      color: e.key == mineEmoji
                          ? AppColors.lime
                          : AppColors.black,
                    ),
                  ),
                  child: Text(
                    e.value > 1 ? '${e.key} ${e.value}' : e.key,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Deslizar la burbuja hacia la derecha para responder.
class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  static const _trigger = 56.0;
  double _dx = 0;
  bool _armed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (d) {
        final next = (_dx + d.delta.dx).clamp(0.0, 80.0);
        final armed = next >= _trigger;
        if (armed && !_armed) Feedback.forLongPress(context);
        setState(() {
          _dx = next;
          _armed = armed;
        });
      },
      onHorizontalDragEnd: (_) {
        if (_armed) widget.onReply();
        setState(() {
          _dx = 0;
          _armed = false;
        });
      },
      onHorizontalDragCancel: () => setState(() {
        _dx = 0;
        _armed = false;
      }),
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dx > 0)
            Opacity(
              opacity: (_dx / _trigger).clamp(0.0, 1.0),
              child: const Icon(Icons.reply_rounded, color: AppColors.lime),
            ),
          AnimatedContainer(
            duration: _dx == 0 ? AppDurations.normal : Duration.zero,
            curve: AppCurves.standard,
            transform: Matrix4.translationValues(_dx, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
