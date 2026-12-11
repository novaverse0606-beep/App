import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/date_labels.dart';
import '../../features/auth/application/session.dart';
import '../../features/chats/application/chat_providers.dart';
import '../../features/chats/presentation/widgets/chat_identity.dart';
import '../../shared/widgets/widgets.dart';
import '../application/ai_core_providers.dart';
import '../domain/memory_entry.dart';

/// Lo que el asistente recuerda del usuario: ver, añadir y borrar.
class MemoriesScreen extends ConsumerWidget {
  const MemoriesScreen({super.key});

  static const maxLength = 500;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _AddMemoryDialog(),
    );
    if (text == null || !context.mounted) return;
    final result = await ref.read(aiGatewayProvider).remember(text);
    if (!context.mounted) return;
    result.fold(
      (_) => context.showSnack('Recuerdo guardado'),
      context.showFailure,
    );
  }

  Future<void> _deleteAll(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Borrar todos los recuerdos',
      message:
          'El asistente olvidará todo lo que sabe de ti. No se puede deshacer.',
      confirmLabel: 'Borrar todo',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final result = await ref
        .read(memoryRepositoryProvider)
        .deleteAll(ref.read(currentUidProvider));
    if (!context.mounted) return;
    result.fold(
      (_) => context.showSnack('Recuerdos borrados'),
      context.showFailure,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memories = ref.watch(memoriesProvider);
    final enabled = ref.watch(aiSettingsProvider).value?.enabled ?? false;
    final hasAny = memories.value?.isNotEmpty ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recuerdos'),
        actions: [
          if (hasAny)
            IconButton(
              tooltip: 'Borrar todos',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _deleteAll(context, ref),
            ),
        ],
      ),
      floatingActionButton: enabled
          ? FloatingActionButton(
              tooltip: 'Añadir recuerdo',
              onPressed: () => _add(context, ref),
              child: const Icon(Icons.add_rounded),
            )
          : null,
      body: ResponsiveCenter(
        child: memories.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudieron cargar tus recuerdos.',
            onRetry: () => ref.invalidate(memoriesProvider),
          ),
          data: (items) => items.isEmpty
              ? EmptyState(
                  icon: Icons.bookmarks_outlined,
                  title: 'Sin recuerdos',
                  message: enabled
                      ? 'Añade algo que quieras que el asistente sepa, o '
                            'autoriza un chat para que aprenda de tus mensajes.'
                      : 'Activa el asistente para que pueda recordar cosas '
                            'sobre ti.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: items.length,
                  itemBuilder: (_, i) => MemoryTile(entry: items[i]),
                ),
        ),
      ),
    );
  }
}

class MemoryTile extends ConsumerWidget {
  const MemoryTile({super.key, required this.entry});

  final MemoryEntry entry;

  IconData get _icon => switch (entry.kind) {
    MemoryKind.preference => Icons.favorite_outline_rounded,
    MemoryKind.summary => Icons.notes_rounded,
    MemoryKind.fact => Icons.lightbulb_outline_rounded,
  };

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final result = await ref
        .read(memoryRepositoryProvider)
        .delete(ref.read(currentUidProvider), entry.id);
    if (!context.mounted) return;
    result.fold(
      (_) => context.showSnack('Recuerdo borrado'),
      context.showFailure,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final chatId = entry.source?.chatId;
    final uid = ref.watch(currentUidProvider);
    String origin = 'Añadido por ti';
    if (chatId != null) {
      final chat = ref.watch(chatProvider(chatId)).value;
      origin = chat == null
          ? 'De un chat'
          : 'De ${ChatIdentity.resolve(ref, chat, uid).title}';
    }
    final at = entry.createdAt;
    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        color: AppColors.danger,
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.white),
      ),
      onDismissed: (_) => _delete(context, ref),
      child: ListTile(
        leading: Icon(_icon, color: AppColors.lime),
        title: Text(entry.text),
        subtitle: Text(
          [origin, if (at != null) DateLabels.ago(at, now)].join(' · '),
          style: const TextStyle(color: AppColors.greyLight),
        ),
        trailing: IconButton(
          tooltip: 'Borrar recuerdo',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => _delete(context, ref),
        ),
      ),
    );
  }
}

class _AddMemoryDialog extends StatefulWidget {
  const _AddMemoryDialog();

  @override
  State<_AddMemoryDialog> createState() => _AddMemoryDialogState();
}

class _AddMemoryDialogState extends State<_AddMemoryDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.length < 3) return;
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nuevo recuerdo'),
    content: AppTextField(
      controller: _controller,
      hint: 'Ej.: Prefiero que me escriban por la mañana',
      autofocus: true,
      maxLength: MemoriesScreen.maxLength,
      maxLines: 4,
      minLines: 2,
      textCapitalization: TextCapitalization.sentences,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      TextButton(onPressed: _submit, child: const Text('Guardar')),
    ],
  );
}
