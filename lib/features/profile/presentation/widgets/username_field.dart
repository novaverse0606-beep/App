import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_constants.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../application/profile_providers.dart';
import '../../domain/app_user.dart';

enum _Availability { idle, checking, available, taken, error }

/// Campo de nombre de usuario: valida el formato y comprueba en vivo
/// (con espera de 450 ms) si está libre. El valor final lo vuelve a
/// comprobar la transacción del servidor.
class UsernameField extends ConsumerStatefulWidget {
  const UsernameField({
    super.key,
    required this.controller,
    this.currentUsername,
    this.enabled = true,
  });

  final TextEditingController controller;

  /// Username actual (edición): se considera disponible.
  final String? currentUsername;
  final bool enabled;

  @override
  ConsumerState<UsernameField> createState() => _UsernameFieldState();
}

class _UsernameFieldState extends ConsumerState<UsernameField> {
  static const _debounce = Duration(milliseconds: 450);
  Timer? _timer;
  _Availability _status = _Availability.idle;
  String _checked = '';

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onChanged(String raw) {
    _timer?.cancel();
    final name = ProfileValidator.normalizeUsername(raw);
    if (ProfileValidator.username(name) != null ||
        name == widget.currentUsername) {
      setState(() => _status = _Availability.idle);
      return;
    }
    setState(() => _status = _Availability.checking);
    _timer = Timer(_debounce, () => _check(name));
  }

  Future<void> _check(String name) async {
    final result = await ref
        .read(profileRepositoryProvider)
        .isUsernameAvailable(name);
    if (!mounted ||
        ProfileValidator.normalizeUsername(widget.controller.text) != name) {
      return;
    }
    setState(() {
      _checked = name;
      _status = switch (result) {
        Ok(value: true) => _Availability.available,
        Ok(value: false) => _Availability.taken,
        Err() => _Availability.error,
      };
    });
  }

  String? _validate(String? raw) {
    final format = ProfileValidator.username(raw ?? '');
    if (format != null) return format;
    if (_status == _Availability.taken &&
        _checked == ProfileValidator.normalizeUsername(raw ?? '')) {
      return 'Ese nombre de usuario ya está en uso.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final suffix = switch (_status) {
      _Availability.checking => const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      _Availability.available => const Icon(
        Icons.check_circle_rounded,
        color: AppColors.lime,
        semanticLabel: 'Disponible',
      ),
      _Availability.taken => const Icon(
        Icons.cancel_rounded,
        color: AppColors.danger,
        semanticLabel: 'No disponible',
      ),
      _ => null,
    };
    return AppTextField(
      controller: widget.controller,
      label: 'Nombre de usuario',
      prefixIcon: Icons.alternate_email_rounded,
      helperText: _status == _Availability.available
          ? '¡Disponible!'
          : 'Letras, números, "_" y "." · único',
      maxLength: AppLimits.usernameMaxLength,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.newUsername],
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]')),
        LowerCaseTextFormatter(),
      ],
      validator: _validate,
      onChanged: _onChanged,
      enabled: widget.enabled,
      suffix: suffix,
    );
  }
}

class LowerCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue value,
  ) => value.copyWith(text: value.text.toLowerCase());
}
