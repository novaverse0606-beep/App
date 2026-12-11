import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../contacts/application/contacts_providers.dart';
import '../../profile/domain/app_user.dart';
import '../../profile/presentation/widgets/user_search.dart';
import '../application/chat_providers.dart';

/// Empezar una conversación: con un contacto, con alguien buscado por
/// nombre o @usuario, o crear un grupo / canal.
class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});

  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen>
    with UserSearchMixin {
  bool _opening = false;

  @override
  void dispose() {
    cancelSearch();
    super.dispose();
  }

  Future<void> _open(AppUser user) async {
    if (_opening) return;
    setState(() => _opening = true);
    final me = ref.read(currentUidProvider);
    final result = await ref
        .read(chatRepositoryProvider)
        .openDirectChat(me, user.uid);
    if (!mounted) return;
    setState(() => _opening = false);
    switch (result) {
      case Ok(:final value):
        // Sustituye esta pantalla por la conversación.
        context.pushReplacement(AppRoutes.chat(value));
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nuevo chat'),
        bottom: _opening || searching
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: ResponsiveCenter(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: AppSearchField(
                hint: 'Nombre o @usuario',
                onChanged: onSearchChanged,
              ),
            ),
            Expanded(child: searchQuery.isEmpty ? _start(context) : _results()),
          ],
        ),
      ),
    );
  }

  /// Sin búsqueda: accesos a grupos/canales y la lista de contactos.
  Widget _start(BuildContext context) {
    final contacts = ref.watch(contactUsersProvider);
    final users = contacts.value ?? const <AppUser>[];
    return ListView(
      children: [
        _ActionTile(
          icon: Icons.group_add_rounded,
          label: 'Nuevo grupo',
          onTap: () => context.push(AppRoutes.newGroup),
        ),
        _ActionTile(
          icon: Icons.campaign_rounded,
          label: 'Nuevo canal',
          onTap: () => context.push(AppRoutes.newChannel),
        ),
        _ActionTile(
          icon: Icons.travel_explore_rounded,
          label: 'Explorar canales públicos',
          onTap: () => context.push(AppRoutes.exploreChannels),
        ),
        const SectionHeader('Contactos'),
        if (contacts.isLoading)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (users.isEmpty)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Text(
              'Aún no tienes contactos. Busca a alguien por su nombre o '
              '@usuario.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.greyLight),
            ),
          )
        else
          for (final u in users)
            UserTile(user: u, enabled: !_opening, onTap: () => _open(u)),
      ],
    );
  }

  Widget _results() => switch ((searchError, searchResults.isEmpty)) {
    (final String error, _) => ErrorState(
      message: error,
      onRetry: () => onSearchChanged(searchQuery),
    ),
    (null, true) when !searching => EmptyState(
      icon: Icons.search_off_rounded,
      title: 'Sin resultados',
      message: 'No encontramos a nadie con «$searchQuery».',
    ),
    _ => ListView.builder(
      itemCount: searchResults.length,
      itemBuilder: (context, i) {
        final user = searchResults[i];
        return UserTile(
          user: user,
          enabled: !_opening,
          onTap: () => _open(user),
        );
      },
    ),
  };
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.xs,
    ),
    leading: Container(
      width: 48,
      height: 48,
      decoration: const BoxDecoration(
        color: AppColors.lime,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: AppColors.black),
    ),
    title: Text(label, style: Theme.of(context).textTheme.titleMedium),
    onTap: onTap,
  );
}
