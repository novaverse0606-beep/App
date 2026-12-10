import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../application/chat_controller.dart';
import '../../../voice/domain/waveform.dart';
import 'message_bubble.dart' show fileIcon;

/// Adjunto propio que se está subiendo, con su progreso real.
class UploadBubble extends StatelessWidget {
  const UploadBubble({super.key, required this.upload});

  final PendingUpload upload;

  @override
  Widget build(BuildContext context) {
    final percent = (upload.progress * 100).round();
    final progress = Stack(
      alignment: Alignment.center,
      children: [
        SizedBox.square(
          dimension: 44,
          child: CircularProgressIndicator(
            value: upload.progress <= 0 ? null : upload.progress,
            strokeWidth: 3,
            backgroundColor: AppColors.greyMid,
          ),
        ),
        Text('$percent%', style: Theme.of(context).textTheme.labelSmall),
      ],
    );
    return Semantics(
      label: 'Subiendo ${upload.name}, $percent %',
      excludeSemantics: true,
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            0,
          ),
          child: Container(
            width: upload.isImage ? 220 : 260,
            padding: const EdgeInsets.all(AppSpacing.xs),
            decoration: const BoxDecoration(
              color: AppColors.greyMid,
              borderRadius: AppRadius.lgAll,
            ),
            child: upload.isImage
                ? ClipRRect(
                    borderRadius: AppRadius.mdAll,
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(
                            upload.localFile,
                            fit: BoxFit.cover,
                            cacheWidth: 440,
                            color: AppColors.black.withValues(alpha: 0.45),
                            colorBlendMode: BlendMode.darken,
                            errorBuilder: (_, _, _) =>
                                const ColoredBox(color: AppColors.greyDark),
                          ),
                          Center(child: progress),
                        ],
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      children: [
                        Icon(
                          upload.kind == UploadKind.voice
                              ? Icons.mic_rounded
                              : fileIcon(''),
                          color: AppColors.greyLight,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            upload.duration == null
                                ? upload.name
                                : '${upload.name} · '
                                      '${Waveform.formatDuration(upload.duration!)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        progress,
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
