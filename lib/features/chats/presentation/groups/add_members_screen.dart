import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/result.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/application/session.dart';
import '../../../profile/domain/app_user.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat.dart';
import 'member_picker.dart';

/// Añadir miembros (o suscriptores) a un grupo o canal.
class AddMembersScreen extends ConsumerStatefulWidget {
  const AddMembersScreen({super.key, required this.chatId});

  final String chatId;

  @override
  ConsumerState<AddMembersScreen> createState() => _AddMembersScreenState();
}

class _AddMembersScreenState extends ConsumerState<AddMembersScreen> {
  Map<String, AppUser> _selected = const {};
  bool _saving = false;

  Future<void> _add(Chat chat) async {
    setState(() => _saving = true);
    final result = await ref
        .read(groupRepositoryProvider)
        .addMembers(
          ref.read(currentUidProvider),
          chat,
          _selected.keys.toList(),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Ok():
        context
          ..showSnack(
            _selected.length == 1
                ? '${_selected.values.first.displayName} añadido'
                : '${_selected.length} personas añadidas',
          )
          ..pop();
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatProvider(widget.chatId)).value;
    if (chat == null) {
      return Scaffold(appBar: AppBar(), body: const LoadingView());
    }
    final channel = chat.type == ChatType.channel;
    return Scaffold(
      appBar: AppBar(
        title: Text(channel ? 'Añadir suscriptores' : 'Añadir miembros'),
        bottom: _saving
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      floatingActionButton: _selected.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: 'Añadir',
              onPressed: _saving ? null : () => _add(chat),
              child: const Icon(Icons.check_rounded),
            ),
      body: ResponsiveCenter(
        child: MemberPicker(
          selected: _selected,
          excluded: chat.members.toSet(),
          max: chat.maxMembers - chat.members.length,
          onChanged: (s) => setState(() => _selected = s),
        ),
      ),
    );
  }
}
