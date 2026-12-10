import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/config/app_constants.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../profile/presentation/widgets/username_field.dart';
import '../application/auth_controller.dart';
import 'widgets/auth_scaffold.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _username, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final result = await ref
        .read(authControllerProvider.notifier)
        .register(
          displayName: _name.text,
          username: _username.text,
          email: _email.text,
          password: _password.text,
        );
    if (!mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authControllerProvider);
    return AuthScaffold(
      title: 'Crea tu cuenta',
      subtitle: 'Elige cómo te verán los demás en ${AppStrings.appName}.',
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                controller: _name,
                label: 'Nombre visible',
                prefixIcon: Icons.badge_outlined,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                maxLength: AppLimits.displayNameMaxLength,
                validator: AuthValidator.displayName,
                enabled: !busy,
              ),
              const SizedBox(height: AppSpacing.md),
              UsernameField(controller: _username, enabled: !busy),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _email,
                label: 'Correo electrónico',
                prefixIcon: Icons.alternate_email_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: AuthValidator.email,
                enabled: !busy,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _password,
                label: 'Contraseña',
                prefixIcon: Icons.lock_outline_rounded,
                obscure: true,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                helperText: 'Mínimo ${AuthValidator.minPassword} caracteres.',
                validator: AuthValidator.password,
                enabled: !busy,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _confirm,
                label: 'Repite la contraseña',
                prefixIcon: Icons.lock_outline_rounded,
                obscure: true,
                textInputAction: TextInputAction.done,
                validator: (v) => v != _password.text
                    ? 'Las contraseñas no coinciden.'
                    : null,
                onSubmitted: (_) => _submit(),
                enabled: !busy,
              ),
              const SizedBox(height: AppSpacing.xl),
              AppButton(
                label: 'Crear cuenta',
                isLoading: busy,
                onPressed: _submit,
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthSwitchLink(
                question: '¿Ya tienes cuenta?',
                action: 'Iniciar sesión',
                onPressed: busy ? null : () => context.go(AppRoutes.login),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
