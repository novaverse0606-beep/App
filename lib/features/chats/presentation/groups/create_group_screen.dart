import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/application/session.dart';
import '../../../profile/domain/app_user.dart';
import '../../../profile/presentation/widgets/avatar_picker.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat.dart';
import '../../domain/group_repository.dart';
import 'member_picker.dart';

/// Crear un grupo (elegir miembros → nombre y foto) o un canal (nombre,
/// foto, descripción y visibilidad; los suscriptores llegan después).
class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key, required this.type});

  final ChatType type;

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  Map<String, AppUser> _members = const {};
  File? _photo;
  bool _isPublic = false;
  bool _saving = false;
  late bool _pickingMembers = !_isChannel;

  bool get _isChannel => widget.type == ChatType.channel;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final result = await ref
        .read(groupRepositoryProvider)
        .create(
          ref.read(currentUidProvider),
          NewGroup(
            type: widget.type,
            title: _title.text,
            description: _description.text,
            memberIds: _members.keys.toList(),
            photo: _photo,
            isPublic: _isPublic,
          ),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Ok(:final value):
        // Vuelve a la lista de chats y abre el nuevo.
        context.go(AppRoutes.chats);
        unawaited(context.push(AppRoutes.chat(value)));
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final noun = _isChannel ? 'canal' : 'grupo';
    if (_pickingMembers) {
      return Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nuevo $noun'),
              Text(
                _members.isEmpty
                    ? 'Añade miembros'
                    : '${_members.length} seleccionado'
                          '${_members.length == 1 ? '' : 's'}',
                style: Theme.of(context).textTheme.labelSmall!
                    .copyWith(color: AppColors.greyLight),
              ),
            ],
          ),
        ),
        floatingActionButton: _members.isEmpty
            ? null
            : FloatingActionButton(
                tooltip: 'Siguiente',
                onPressed: () => setState(() => _pickingMembers = false),
                child: const Icon(Icons.arrow_forward_rounded),
              ),
        body: ResponsiveCenter(
          child: MemberPicker(
            selected: _members,
            max: Chat.maxGroupMembers - 1,
            onChanged: (m) => setState(() => _members = m),
          ),
        ),
      );
    }
    return PopScope(
      // En grupos, "atrás" vuelve a la selección de miembros.
      canPop: _isChannel,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) setState(() => _pickingMembers = true);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Nuevo $noun')),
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
                    localFile: _photo,
                    enabled: !_saving,
                    onChanged: (c) => setState(() => _photo = c.file),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                AppTextField(
                  controller: _title,
                  label: 'Nombre del $noun',
                  maxLength: NewGroup.maxTitle,
                  textCapitalization: TextCapitalization.sentences,
                  enabled: !_saving,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Escribe un nombre.' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _description,
                  label: 'Descripción (opcional)',
                  maxLength: NewGroup.maxDescription,
                  maxLines: 4,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  enabled: !_saving,
                ),
                if (_isChannel) ...[
                  const SizedBox(height: AppSpacing.md),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Canal público'),
                    subtitle: const Text(
                      'Cualquiera puede encontrarlo, leerlo y unirse. Si es '
                      'privado, solo los administradores añaden suscriptores.',
                    ),
                    value: _isPublic,
                    onChanged: _saving
                        ? null
                        : (v) => setState(() => _isPublic = v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'En un canal solo los administradores publican.',
                    style: Theme.of(context).textTheme.bodyMedium!
                        .copyWith(color: AppColors.greyLight),
                  ),
                ] else ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '${_members.length + 1} miembros (incluido tú)',
                    style: Theme.of(context).textTheme.bodyMedium!
                        .copyWith(color: AppColors.greyLight),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                AppButton(
                  label: 'Crear $noun',
                  icon: Icons.check_rounded,
                  isLoading: _saving,
                  onPressed: _create,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
