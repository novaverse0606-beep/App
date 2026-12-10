import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/application/session.dart';
import '../application/profile_providers.dart';
import '../domain/app_user.dart';
import 'widgets/avatar_picker.dart';
import 'widgets/username_field.dart';

class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    return user == null
        ? const Scaffold(body: LoadingView())
        : _EditProfileForm(user: user);
  }
}

class _EditProfileForm extends ConsumerStatefulWidget {
  const _EditProfileForm({required this.user});

  final AppUser user;

  @override
  ConsumerState<_EditProfileForm> createState() => _EditProfileFormState();
}

class _EditProfileFormState extends ConsumerState<_EditProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.displayName);
  late final _username = TextEditingController(text: widget.user.username);
  late final _bio = TextEditingController(text: widget.user.bio);
  File? _newPhoto;
  bool _removePhoto = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _onPhoto(AvatarChange change) => setState(() {
    _newPhoto = change.file;
    _removePhoto = change.remove;
  });

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final result = await ref
        .read(profileControllerProvider.notifier)
        .save(
          original: widget.user,
          displayName: _name.text,
          username: _username.text,
          bio: _bio.text,
          newPhoto: _newPhoto,
          removePhoto: _removePhoto,
        );
    if (!mounted) return;
    switch (result) {
      case Ok():
        context.showSnack('Perfil actualizado');
        context.pop();
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(profileControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar perfil'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: TextButton(
              onPressed: busy ? null : _save,
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Guardar'),
            ),
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Center(
                child: AvatarPicker(
                  initials: widget.user.initials,
                  photoUrl: _removePhoto ? null : widget.user.photoUrl,
                  localFile: _newPhoto,
                  onChanged: _onPhoto,
                  enabled: !busy,
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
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
              UsernameField(
                controller: _username,
                currentUsername: widget.user.username,
                enabled: !busy,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _bio,
                label: 'Biografía',
                hint: 'Cuéntales algo sobre ti',
                prefixIcon: Icons.short_text_rounded,
                maxLength: AppLimits.bioMaxLength,
                maxLines: 4,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => ProfileValidator.bio(v ?? ''),
                enabled: !busy,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
