import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/zync_logo.dart';

/// Splash: la marca se dibuja, se enciende un halo lima y aparece el nombre.
/// Comienza exactamente como el arranque nativo (fondo negro + marca) para
/// que no haya saltos visuales.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onFinished});

  /// Se llama una sola vez al terminar la animación.
  final VoidCallback onFinished;

  static const duration = Duration(milliseconds: 1500);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  late final Animation<double> _stroke = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 0.55, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _glow = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.35, 0.8, curve: Curves.easeOut),
  );
  late final Animation<double> _word = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.5, 0.85, curve: AppCurves.emphasized),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _c.duration = reduce
        ? const Duration(milliseconds: 300)
        : SplashScreen.duration;
    _c.forward().whenCompleteOrCancel(() {
      if (mounted && _c.isCompleted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 220,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(
                      opacity: _glow.value,
                      child: Container(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [Color(0x38B7FF00), Color(0x00B7FF00)],
                          ),
                        ),
                      ),
                    ),
                    ZyncMark(size: 96, progress: _stroke.value),
                  ],
                ),
              ),
              Opacity(
                opacity: _word.value,
                child: Transform.translate(
                  offset: Offset(0, 12 * (1 - _word.value)),
                  child: Text(
                    AppStrings.appName.toLowerCase(),
                    style: Theme.of(context).textTheme.displaySmall!.copyWith(
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
