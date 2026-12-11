import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../contacts/application/contacts_providers.dart';
import '../../../profile/domain/app_user.dart';
import '../../../profile/presentation/widgets/user_search.dart';

/// Selección de personas: contactos y, al escribir, cualquier usuario.
/// Las ya incluidas en [excluded] aparecen deshabilitadas.
class MemberPicker extends ConsumerStatefulWidget {
  const MemberPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.excluded = const {},
    this.max,
  });

  final Map<String, AppUser> selected;
  final ValueChanged<Map<String, AppUser>> onChanged;
  final Set<String> excluded;

  /// Máximo seleccionable.
  final int? max;

  @override
  ConsumerState<MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends ConsumerState<MemberPicker>
    with UserSearchMixin {
  @override
  void dispose() {
    cancelSearch();
    super.dispose();
  }

  void _toggle(AppUser user) {
    final next = Map.of(widget.selected);
    if (next.remove(user.uid) == null) {
      if (widget.max != null && next.length >= widget.max!) {
        context.showSnack('Máximo ${widget.max} personas.', isError: true);
        return;
      }
      next[user.uid] = user;
    }
    widget.onChanged(next);
  }

  Widget _tile(AppUser user) {
    final already = widget.excluded.contains(user.uid);
    final checked = already || widget.selected.containsKey(user.uid);
    return UserTile(
      user: user,
      enabled: !already,
      subtitle: already ? 'Ya es miembro' : null,
      onTap: already ? null : () => _toggle(user),
      trailing: Checkbox(
        value: checked,
        onChanged: already ? null : (_) => _toggle(user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(contactUsersProvider).value ?? const [];
    final selected = widget.selected.values.toList();
    return Column(
      children: [
        if (selected.isNotEmpty)
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                0,
              ),
              itemCount: selected.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, i) {
                final u = selected[i];
                return Semantics(
                  button: true,
                  label: 'Quitar a ${u.displayName}',
                  child: GestureDetector(
                    onTap: () => _toggle(u),
                    child: SizedBox(
                      width: 60,
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              UserAvatar(
                                initials: u.initials,
                                photoUrl: u.photoUrl,
                                size: 52,
                              ),
                              const Positioned(
                                right: -2,
                                bottom: -2,
                                child: CircleAvatar(
                                  radius: 10,
                                  backgroundColor: AppColors.greyMid,
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: AppColors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            u.displayName.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppSearchField(
            hint: 'Buscar por nombre o @usuario',
            onChanged: onSearchChanged,
          ),
        ),
        if (searching) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: searchQuery.isEmpty
              ? (contacts.isEmpty
                    ? const EmptyState(
                        icon: Icons.person_search_rounded,
                        title: 'Busca personas',
                        message:
                            'Escribe un nombre o @usuario. Tus contactos '
                            'aparecerán aquí.',
                      )
                    : ListView(
                        children: [
                          const SectionHeader('Contactos'),
                          for (final u in contacts) _tile(u),
                        ],
                      ))
              : switch ((searchError, searchResults.isEmpty)) {
                  (final String e, _) => ErrorState(
                    message: e,
                    onRetry: () => onSearchChanged(searchQuery),
                  ),
                  (null, true) when !searching => EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Sin resultados',
                    message: 'No encontramos a nadie con «$searchQuery».',
                  ),
                  _ => ListView(
                    children: [for (final u in searchResults) _tile(u)],
                  ),
                },
        ),
      ],
    );
  }
}
