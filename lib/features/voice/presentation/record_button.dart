import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../application/voice_providers.dart';
import '../application/voice_recording.dart';

/// Botón de micrófono.
/// - Mantener pulsado: graba; soltar envía; deslizar a la izquierda cancela;
///   deslizar hacia arriba bloquea (sigue grabando sin el dedo).
/// - Tocar: empieza una grabación ya bloqueada (cómodo y accesible).
class RecordButton extends ConsumerStatefulWidget {
  const RecordButton({super.key, required this.chatId});

  final String chatId;

  static const cancelDistance = 110.0;
  static const lockDistance = 80.0;

  @override
  ConsumerState<RecordButton> createState() => _RecordButtonState();
}

class _RecordButtonState extends ConsumerState<RecordButton> {
  Offset _drag = Offset.zero;
  bool _holding = false;

  VoiceRecordingController get _controller =>
      ref.read(voiceRecordingProvider(widget.chatId).notifier);

  Future<void> _start({required bool locked}) async {
    final result = await _controller.start(locked: locked);
    if (!mounted) return;
    switch (result) {
      case RecordStart.started:
        unawaited(HapticFeedback.mediumImpact());
      case RecordStart.denied:
        _holding = false;
        context.showSnack(
          'Permite el acceso al micrófono para grabar notas de voz.',
          isError: true,
        );
      case RecordStart.permanentlyDenied:
        _holding = false;
        final open = await showConfirmDialog(
          context,
          title: 'Micrófono desactivado',
          message:
              'Para grabar notas de voz, activa el permiso de micrófono '
              'en los ajustes de la app.',
          confirmLabel: 'Abrir ajustes',
        );
        if (open) await ref.read(micPermissionProvider).openSettings();
      case RecordStart.failed:
        _holding = false;
        context.showSnack('No se pudo empezar a grabar.', isError: true);
    }
  }

  Future<void> _finish() async {
    final result = await _controller.finish();
    if (!mounted) return;
    switch (result) {
      case TooShort():
        context.showSnack('Mantén pulsado para grabar, suelta para enviar.');
      case Sent(result: Err(:final failure)):
        context.showFailure(failure);
      case Sent():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rec = ref.watch(voiceRecordingProvider(widget.chatId));
    final active = rec.active && !rec.locked;
    final lockHint = active && -_drag.dy > 20;
    return Semantics(
      button: true,
      label: 'Grabar nota de voz',
      hint: 'Toca para grabar sin mantener pulsado',
      excludeSemantics: true,
      onTap: () => _start(locked: true),
      child: GestureDetector(
        onTap: () => _start(locked: true),
        onLongPressStart: (_) {
          _holding = true;
          _drag = Offset.zero;
          _start(locked: false);
        },
        onLongPressMoveUpdate: (d) {
          if (!_holding) return;
          setState(() => _drag = d.offsetFromOrigin);
          if (!ref.read(voiceRecordingProvider(widget.chatId)).active) return;
          if (d.offsetFromOrigin.dx < -RecordButton.cancelDistance) {
            _holding = false;
            HapticFeedback.lightImpact();
            _controller.cancel();
          } else if (d.offsetFromOrigin.dy < -RecordButton.lockDistance) {
            _holding = false;
            HapticFeedback.selectionClick();
            _controller.lock();
          }
        },
        onLongPressEnd: (_) {
          final wasHolding = _holding;
          _holding = false;
          setState(() => _drag = Offset.zero);
          final now = ref.read(voiceRecordingProvider(widget.chatId));
          if (wasHolding && now.active && !now.locked) _finish();
        },
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (active)
              Positioned(
                bottom: 56,
                child: AnimatedContainer(
                  duration: AppDurations.of(context, AppDurations.fast),
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.sm,
                    horizontal: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: lockHint ? AppColors.limeSoft : AppColors.greyDark,
                    borderRadius: AppRadius.pill,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: lockHint ? AppColors.lime : AppColors.greyLight,
                  ),
                ),
              ),
            Transform.translate(
              offset: active ? Offset(_drag.dx.clamp(-120, 0), 0) : Offset.zero,
              child: AnimatedContainer(
                duration: AppDurations.of(context, AppDurations.fast),
                width: active ? 56 : 44,
                height: active ? 56 : 44,
                decoration: BoxDecoration(
                  color: active ? AppColors.lime : AppColors.greyDark,
                  shape: BoxShape.circle,
                  boxShadow: active ? AppGlow.lime() : AppGlow.none,
                ),
                child: Icon(
                  Icons.mic_rounded,
                  color: active ? AppColors.onLime : AppColors.greyLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
