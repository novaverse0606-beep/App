import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/application/session.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat.dart';

/// Buscar canales públicos por nombre.
class ExploreChannelsScreen extends ConsumerStatefulWidget {
  const ExploreChannelsScreen({super.key});

  @override
  ConsumerState<ExploreChannelsScreen> createState() =>
      _ExploreChannelsScreenState();
}

class _ExploreChannelsScreenState extends ConsumerState<ExploreChannelsScreen> {
  Timer? _timer;
  String _query = '';
  bool _searching = false;
  List<Chat> _results = const [];
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _timer?.cancel();
    setState(() {
      _query = value.trim();
      _error = null;
      _searching = _query.isNotEmpty;
      if (_query.isEmpty) _results = const [];
    });
    if (_query.isEmpty) return;
    _timer = Timer(const Duration(milliseconds: 350), () => _search(_query));
  }

  Future<void> _search(String query) async {
    final result = await ref
        .read(groupRepositoryProvider)
        .searchPublicChannels(query);
    if (!mounted || query != _query) return;
    setState(() {
      _searching = false;
      switch (result) {
        case Ok(:final value):
          _results = value;
        case Err(:final failure):
          _error = failure.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Canales públicos'),
        bottom: _searching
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
                hint: 'Nombre del canal',
                autofocus: true,
                onChanged: _onChanged,
              ),
            ),
            Expanded(
              child: switch ((_query.isEmpty, _error)) {
                (true, _) => const EmptyState(
                  icon: Icons.travel_explore_rounded,
                  title: 'Descubre canales',
                  message:
                      'Busca canales públicos por su nombre. Podrás leerlos '
                      'antes de unirte.',
                ),
                (false, final String e) => ErrorState(
                  message: e,
                  onRetry: () => _onChanged(_query),
                ),
                _ when _results.isEmpty && !_searching => EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Sin resultados',
                  message: 'No hay canales públicos con «$_query».',
                ),
                _ => ListView.builder(
                  itemCount: _results.length,
                  itemBuilder: (context, i) {
                    final c = _results[i];
                    final n = c.members.length;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xs,
                      ),
                      leading: UserAvatar(
                        initials: '',
                        photoUrl: c.photoUrl,
                        icon: c.photoUrl == null
                            ? Icons.campaign_rounded
                            : null,
                      ),
                      title: Text(
                        c.title ?? 'Canal',
                        style: text.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          '$n suscriptor${n == 1 ? '' : 'es'}',
                          if (c.description case final d? when d.isNotEmpty) d,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium!.copyWith(
                          color: AppColors.greyLight,
                        ),
                      ),
                      trailing: c.isMember(uid)
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.lime,
                            )
                          : null,
                      onTap: () => context.push(AppRoutes.chat(c.id)),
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
