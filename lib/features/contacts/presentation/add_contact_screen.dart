import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../profile/domain/app_user.dart';
import '../../profile/presentation/widgets/user_search.dart';
import '../application/contacts_providers.dart';

/// Buscar personas y agregarlas a contactos.
class AddContactScreen extends ConsumerStatefulWidget {
  const AddContactScreen({super.key});

  @override
  ConsumerState<AddContactScreen> createState() => _AddContactScreenState();
}

class _AddContactScreenState extends ConsumerState<AddContactScreen>
    with UserSearchMixin {
  final _busy = <String>{};

  @override
  void dispose() {
    cancelSearch();
    super.dispose();
  }

  Future<void> _add(AppUser user) async {
    setState(() => _busy.add(user.uid));
    final result = await ref
        .read(contactsRepositoryProvider)
        .addContact(ref.read(currentUidProvider), user.uid);
    if (!mounted) return;
    setState(() => _busy.remove(user.uid));
    switch (result) {
      case Ok():
        context.showSnack('${user.displayName} agregado a contactos');
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contactIds = ref.watch(contactIdsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agregar contacto'),
        bottom: searching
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
                autofocus: true,
                onChanged: onSearchChanged,
              ),
            ),
            Expanded(
              child: switch ((searchQuery.isEmpty, searchError)) {
                (true, _) => const EmptyState(
                  icon: Icons.person_search_rounded,
                  title: 'Encuentra a alguien',
                  message: 'Escribe su nombre o su @usuario.',
                ),
                (false, final String error) => ErrorState(
                  message: error,
                  onRetry: () => onSearchChanged(searchQuery),
                ),
                _ when searchResults.isEmpty && !searching => EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Sin resultados',
                  message: 'No encontramos a nadie con «$searchQuery».',
                ),
                _ => ListView.builder(
                  itemCount: searchResults.length,
                  itemBuilder: (context, i) {
                    final user = searchResults[i];
                    final added = contactIds.contains(user.uid);
                    return UserTile(
                      user: user,
                      onTap: () => context.push(AppRoutes.user(user.uid)),
                      trailing: added
                          ? const Tooltip(
                              message: 'Ya es tu contacto',
                              child: Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.lime,
                              ),
                            )
                          : IconButton(
                              tooltip: 'Agregar a ${user.displayName}',
                              icon: const Icon(Icons.person_add_alt_rounded),
                              onPressed: _busy.contains(user.uid)
                                  ? null
                                  : () => _add(user),
                            ),
                    );
                  },
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}
