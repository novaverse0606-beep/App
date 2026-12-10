import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../application/voice_recording.dart';
import '../domain/waveform.dart';
import 'waveform_bars.dart';

/// Ocupa el lugar del campo de texto mientras se graba.
class RecordingStrip extends ConsumerWidget {
  const RecordingStrip({super.key, required this.chatId});

  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rec = ref.watch(voiceRecordingProvider(chatId));
    final controller = ref.read(voiceRecordingProvider(chatId).notifier);
    final text = Theme.of(context).textTheme;
    final timer = Text(
      Waveform.formatDuration(rec.elapsed),
      style: text.titleSmall!.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    return SizedBox(
      height: 48,
      child: Row(
        children: [
          if (rec.locked)
            IconButton(
              tooltip: 'Descartar nota de voz',
              icon: const Icon(Icons.delete_outline_rounded),
              color: AppColors.danger,
              onPressed: controller.cancel,
            )
          else
            const SizedBox(width: AppSpacing.md),
          _RecDot(paused: rec.paused),
          const SizedBox(width: AppSpacing.sm),
          timer,
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: rec.locked
                ? WaveformBars(
                    levels: rec.levels,
                    alignEnd: true,
                    height: 28,
                    activeColor: rec.paused
                        ? AppColors.greyFaint
                        : AppColors.lime,
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      const Icon(
                        Icons.chevron_left_rounded,
                        color: AppColors.greyLight,
                      ),
                      Flexible(
                        child: Text(
                          'Desliza para cancelar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium!.copyWith(
                            color: AppColors.greyLight,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          if (rec.locked)
            IconButton(
              tooltip: rec.paused ? 'Continuar grabando' : 'Pausar grabación',
              icon: Icon(rec.paused ? Icons.mic_rounded : Icons.pause_rounded),
              color: rec.paused ? AppColors.danger : AppColors.white,
              onPressed: rec.paused ? controller.resume : controller.pause,
            ),
        ],
      ),
    );
  }
}

/// Punto rojo que late mientras graba (fijo y gris si está en pausa o si
/// el sistema pide reducir animaciones).
class _RecDot extends StatefulWidget {
  const _RecDot({required this.paused});

  final bool paused;

  @override
  State<_RecDot> createState() => _RecDotState();
}

class _RecDotState extends State<_RecDot> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_RecDot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final still =
        widget.paused ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (still) {
      _anim
        ..stop()
        ..value = 1;
    } else if (!_anim.isAnimating) {
      _anim.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.3, end: 1.0).animate(_anim),
    child: Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: widget.paused ? AppColors.greyLight : AppColors.danger,
        shape: BoxShape.circle,
      ),
    ),
  );
}
