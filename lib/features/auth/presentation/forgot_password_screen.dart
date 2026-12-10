import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../application/auth_controller.dart';
import 'widgets/auth_scaffold.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final result = await ref
        .read(authControllerProvider.notifier)
        .sendPasswordReset(_email.text);
    if (!mounted) return;
    switch (result) {
      case Ok():
        setState(() => _sent = true);
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  void _back() =>
      context.canPop() ? context.pop() : context.go(AppRoutes.login);

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authControllerProvider);
    final text = Theme.of(context).textTheme;
    return AuthScaffold(
      showBack: true,
      title: 'Recuperar contraseña',
      subtitle: 'Te enviaremos un enlace para crear una contraseña nueva.',
      child: AnimatedSwitcher(
        duration: AppDurations.of(context, AppDurations.normal),
        child: _sent
            ? Column(
                key: const ValueKey('sent'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: const BoxDecoration(
                      color: AppColors.limeSoft,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.mark_email_read_outlined,
                          color: AppColors.lime,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'Si existe una cuenta con ${_email.text.trim()}, '
                            'recibirás un correo en unos minutos. Revisa también '
                            'la carpeta de spam.',
                            style: text.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  AppButton(label: 'Volver a iniciar sesión', onPressed: _back),
                ],
              )
            : Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      controller: _email,
                      label: 'Correo electrónico',
                      prefixIcon: Icons.alternate_email_rounded,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.send,
                      autofillHints: const [AutofillHints.email],
                      validator: AuthValidator.email,
                      onSubmitted: (_) => _submit(),
                      enabled: !busy,
                      autofocus: true,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    AppButton(
                      label: 'Enviar enlace',
                      isLoading: busy,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
