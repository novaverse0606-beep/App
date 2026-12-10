import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../chats/domain/message.dart';
import '../application/voice_playback.dart';
import '../domain/waveform.dart';
import 'waveform_bars.dart';

/// Reproductor de una nota de voz dentro de la burbuja: reproducir/pausar,
/// onda que se puede tocar o arrastrar para saltar y velocidad 1×/1,5×/2×.
class VoiceMessagePlayer extends ConsumerWidget {
  const VoiceMessagePlayer({super.key, required this.message});

  final Message message;

  static String speedLabel(double s) =>
      '${s == s.roundToDouble() ? s.toInt() : s.toString().replaceAll('.', ',')}×';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attachment = message.attachment!;
    final playback = ref.watch(
      voicePlaybackProvider.select((p) => p.isCurrent(message.id) ? p : null),
    );
    final speed = ref.watch(voicePlaybackProvider.select((p) => p.speed));
    final controller = ref.read(voicePlaybackProvider.notifier);
    final total = playback?.duration ?? attachment.duration ?? Duration.zero;
    final playing = playback?.playing ?? false;
    final loading = playback?.loading ?? false;
    final showPosition =
        playback != null && (playing || playback.position > Duration.zero);
    final text = Theme.of(context).textTheme;

    Future<void> run(Future<Result<void>> action) async {
      final result = await action;
      if (result case Err(:final failure) when context.mounted) {
        context.showFailure(failure);
      }
    }

    void seekTo(double dx, double width) {
      if (width <= 0) return;
      run(controller.seek(message, dx / width));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: SizedBox(
        width: 240,
        child: Row(
          children: [
            Semantics(
              button: true,
              label: playing ? 'Pausar nota de voz' : 'Reproducir nota de voz',
              excludeSemantics: true,
              child: InkResponse(
                radius: 26,
                onTap: () => run(controller.toggle(message)),
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                  ),
                  child: loading
                      ? const Padding(
                          padding: EdgeInsets.all(11),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.onLime,
                          ),
                        )
                      : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: AppColors.onLime,
                          size: 26,
                        ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Sin LayoutBuilder: la burbuja calcula su ancho
                  // intrínseco. El ancho real se lee al tocar.
                  Builder(
                    builder: (context) {
                      double width() => context.size?.width ?? 0;
                      return Semantics(
                        slider: true,
                        label: 'Posición de la nota de voz',
                        value: Waveform.formatDuration(
                          playback?.position ?? Duration.zero,
                        ),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) => seekTo(d.localPosition.dx, width()),
                          onHorizontalDragUpdate: (d) =>
                              seekTo(d.localPosition.dx, width()),
                          child: WaveformBars(
                            levels: attachment.waveform.isEmpty
                                ? List.filled(Waveform.bars, 0.15)
                                : attachment.waveform,
                            progress: playback?.progress ?? 0,
                            height: 30,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        Waveform.formatDuration(
                          showPosition ? playback.position : total,
                        ),
                        style: text.labelSmall!.copyWith(
                          color: AppColors.greyLight,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const Spacer(),
                      if (playback != null)
                        Semantics(
                          button: true,
                          label: 'Velocidad ${speedLabel(speed)}',
                          excludeSemantics: true,
                          child: InkWell(
                            borderRadius: AppRadius.pill,
                            onTap: controller.cycleSpeed,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: 1,
                              ),
                              decoration: const BoxDecoration(
                                color: AppColors.blackSecondary,
                                borderRadius: AppRadius.pill,
                              ),
                              child: Text(
                                speedLabel(speed),
                                style: text.labelSmall!.copyWith(
                                  color: AppColors.lime,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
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
