import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_labels.dart';
import '../../../shared/widgets/widgets.dart';
import '../../presence/application/presence_providers.dart';
import '../../profile/domain/app_user.dart';
import '../../profile/presentation/widgets/user_search.dart';
import '../application/contacts_providers.dart';

/// Pestaña "Contactos": las personas agregadas, con su estado en línea.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(contactUsersProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contactos'),
        actions: [
          IconButton(
            tooltip: 'Agregar contacto',
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: () => context.push(AppRoutes.addContact),
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: contacts.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorState(
            message: 'No se pudieron cargar tus contactos.',
            onRetry: () => ref.invalidate(contactsProvider),
          ),
          data: (users) {
            if (users.isEmpty) {
              return EmptyState(
                icon: Icons.people_outline_rounded,
                title: 'Sin contactos todavía',
                message:
                    'Busca personas por su nombre o @usuario para '
                    'agregarlas. Verán tus historias si las compartes con '
                    '"Mis contactos".',
                actionLabel: 'Agregar contacto',
                onAction: () => context.push(AppRoutes.addContact),
              );
            }
            final visible = filterUsers(users, _filter);
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: AppSearchField(
                    hint:
                        'Buscar en ${users.length} contacto'
                        '${users.length == 1 ? '' : 's'}',
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'Sin resultados',
                          message: 'Ningún contacto coincide con «$_filter».',
                        )
                      : ListView.builder(
                          itemCount: visible.length,
                          itemBuilder: (context, i) =>
                              ContactTile(user: visible[i]),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Contacto con su presencia; abre el perfil.
class ContactTile extends ConsumerWidget {
  const ContactTile({super.key, required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presence = ref.watch(presenceProvider(user.uid)).value;
    final online = presence?.online ?? false;
    final seen = presence?.lastSeen;
    return UserTile(
      user: user,
      online: online,
      subtitle: online
          ? 'en línea'
          : (seen != null
                ? DateLabels.lastSeen(seen, DateTime.now())
                : '@${user.username}'),
      onTap: () => context.push(AppRoutes.user(user.uid)),
    );
  }
}
