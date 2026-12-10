import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/app_user.dart';
import '../application/chat_providers.dart';

/// Buscar a una persona por nombre o @usuario y abrir un chat directo.
class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});

  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen> {
  static const _debounce = Duration(milliseconds: 350);

  Timer? _timer;
  String _query = '';
  bool _searching = false;
  bool _opening = false;
  List<AppUser> _results = const [];
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _timer?.cancel();
    setState(() => _query = value.trim());
    if (_query.isEmpty) {
      setState(() {
        _results = const [];
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() => _searching = true);
    _timer = Timer(_debounce, () => _search(_query));
  }

  Future<void> _search(String query) async {
    final me = ref.read(currentUidProvider);
    final result = await ref.read(profileRepositoryProvider).searchUsers(query);
    if (!mounted || query != _query) return;
    setState(() {
      _searching = false;
      switch (result) {
        case Ok(:final value):
          _results = [
            for (final u in value)
              if (u.uid != me) u,
          ];
          _error = null;
        case Err(:final failure):
          _error = failure.message;
      }
    });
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
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nuevo chat'),
        bottom: _opening || _searching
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
                onChanged: _onChanged,
              ),
            ),
            Expanded(
              child: switch ((_query.isEmpty, _error, _results.isEmpty)) {
                (true, _, _) => const EmptyState(
                  icon: Icons.person_search_rounded,
                  title: 'Encuentra a alguien',
                  message:
                      'Escribe el nombre o el @usuario de la persona '
                      'con la que quieres hablar.',
                ),
                (false, final String error, _) => ErrorState(
                  message: error,
                  onRetry: () => _onChanged(_query),
                ),
                (false, null, true) when !_searching => EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Sin resultados',
                  message: 'No encontramos a nadie con «$_query».',
                ),
                _ => ListView.builder(
                  itemCount: _results.length,
                  itemBuilder: (context, i) {
                    final user = _results[i];
                    return ListTile(
                      enabled: !_opening,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xs,
                      ),
                      leading: UserAvatar(
                        initials: user.initials,
                        photoUrl: user.photoUrl,
                      ),
                      title: Text(user.displayName, style: text.titleMedium),
                      subtitle: Text(
                        '@${user.username}',
                        style: text.bodyMedium!.copyWith(
                          color: AppColors.greyLight,
                        ),
                      ),
                      onTap: () => _open(user),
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
