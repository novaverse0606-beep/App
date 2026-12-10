import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../application/profile_providers.dart';
import 'widgets/username_field.dart';

/// Para cuentas sin perfil (p. ej. el username se ocupó durante el registro).
class CompleteProfileScreen extends ConsumerStatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  ConsumerState<CompleteProfileScreen> createState() =>
      _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends ConsumerState<CompleteProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final result = await ref
        .read(profileControllerProvider.notifier)
        .completeProfile(username: _username.text, displayName: _name.text);
    if (!mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(profileControllerProvider);
    final signingOut = ref.watch(authControllerProvider);
    return AuthScaffold(
      title: 'Completa tu perfil',
      subtitle: 'Solo falta tu nombre y un nombre de usuario único.',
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
              maxLength: AppLimits.displayNameMaxLength,
              validator: AuthValidator.displayName,
              enabled: !busy,
            ),
            const SizedBox(height: AppSpacing.md),
            UsernameField(controller: _username, enabled: !busy),
            const SizedBox(height: AppSpacing.xl),
            AppButton(label: 'Continuar', isLoading: busy, onPressed: _submit),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: AppButton.ghost(
                label: 'Cerrar sesión',
                isLoading: signingOut,
                onPressed: busy
                    ? null
                    : () => ref.read(authControllerProvider.notifier).signOut(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
