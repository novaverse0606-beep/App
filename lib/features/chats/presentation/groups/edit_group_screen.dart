import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/application/session.dart';
import '../../../profile/presentation/widgets/avatar_picker.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat.dart';
import '../../domain/group_repository.dart';

/// Editar nombre, foto, descripción y visibilidad (administradores).
class EditGroupScreen extends ConsumerWidget {
  const EditGroupScreen({super.key, required this.chatId});

  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(chatProvider(chatId)).value;
    final uid = ref.watch(currentUidProvider);
    if (chat == null) {
      return Scaffold(appBar: AppBar(), body: const LoadingView());
    }
    if (!chat.canManage(uid)) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Solo administradores',
          message: 'No tienes permiso para editar este chat.',
        ),
      );
    }
    return _EditForm(chat: chat, myUid: uid);
  }
}

class _EditForm extends ConsumerStatefulWidget {
  const _EditForm({required this.chat, required this.myUid});

  final Chat chat;
  final String myUid;

  @override
  ConsumerState<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends ConsumerState<_EditForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.chat.title);
  late final _description = TextEditingController(
    text: widget.chat.description,
  );
  late bool _isPublic = widget.chat.isPublic;
  File? _photo;
  bool _removePhoto = false;
  bool _saving = false;

  bool get _isChannel => widget.chat.type == ChatType.channel;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final result = await ref
        .read(groupRepositoryProvider)
        .updateInfo(
          widget.myUid,
          widget.chat,
          title: _title.text,
          description: _description.text,
          photo: _photo,
          removePhoto: _removePhoto,
          isPublic: _isPublic,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Ok():
        context
          ..showSnack('Cambios guardados')
          ..pop();
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final noun = _isChannel ? 'canal' : 'grupo';
    return Scaffold(
      appBar: AppBar(title: Text('Editar $noun')),
      body: ResponsiveCenter(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              Center(
                child: AvatarPicker(
                  title: 'Foto del $noun',
                  initials: '',
                  icon: _isChannel
                      ? Icons.campaign_rounded
                      : Icons.groups_rounded,
                  photoUrl: _removePhoto ? null : widget.chat.photoUrl,
                  localFile: _photo,
                  enabled: !_saving,
                  onChanged: (c) => setState(() {
                    _photo = c.file;
                    _removePhoto = c.remove;
                  }),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              AppTextField(
                controller: _title,
                label: 'Nombre',
                maxLength: NewGroup.maxTitle,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Escribe un nombre.' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _description,
                label: 'Descripción',
                maxLength: NewGroup.maxDescription,
                maxLines: 4,
                minLines: 1,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
              ),
              if (_isChannel)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Canal público'),
                  subtitle: const Text(
                    'Cualquiera puede encontrarlo, leerlo y unirse.',
                  ),
                  value: _isPublic,
                  onChanged: _saving
                      ? null
                      : (v) => setState(() => _isPublic = v),
                ),
              const SizedBox(height: AppSpacing.xl),
              AppButton(label: 'Guardar', isLoading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
