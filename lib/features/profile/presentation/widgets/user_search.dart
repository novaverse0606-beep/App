import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/application/session.dart';
import '../../application/profile_providers.dart';
import '../../domain/app_user.dart';

/// Búsqueda de usuarios por nombre o @usuario con espera entre teclas.
/// La usan "Nuevo chat", "Agregar contacto" y el selector de miembros.
mixin UserSearchMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  static const _debounce = Duration(milliseconds: 350);

  Timer? _searchTimer;
  String searchQuery = '';
  bool searching = false;
  List<AppUser> searchResults = const [];
  String? searchError;

  void cancelSearch() => _searchTimer?.cancel();

  void onSearchChanged(String value) {
    _searchTimer?.cancel();
    final query = value.trim();
    setState(() {
      searchQuery = query;
      searchError = null;
      if (query.isEmpty) {
        searchResults = const [];
        searching = false;
      } else {
        searching = true;
      }
    });
    if (query.isEmpty) return;
    _searchTimer = Timer(_debounce, () => _search(query));
  }

  Future<void> _search(String query) async {
    final me = ref.read(currentUidProvider);
    final result = await ref.read(profileRepositoryProvider).searchUsers(query);
    if (!mounted || query != searchQuery) return;
    setState(() {
      searching = false;
      switch (result) {
        case Ok(:final value):
          searchResults = [
            for (final u in value)
              if (u.uid != me) u,
          ];
          searchError = null;
        case Err(:final failure):
          searchError = failure.message;
      }
    });
  }
}

/// Fila de un usuario: avatar, nombre y @usuario.
class UserTile extends StatelessWidget {
  const UserTile({
    super.key,
    required this.user,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.online = false,
    this.enabled = true,
  });

  final AppUser user;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool online;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      leading: UserAvatar(
        initials: user.initials,
        photoUrl: user.photoUrl,
        online: online,
      ),
      title: Text(
        user.displayName,
        style: text.titleMedium,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        subtitle ?? '@${user.username}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.bodyMedium!.copyWith(color: AppColors.greyLight),
      ),
      trailing: trailing,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
