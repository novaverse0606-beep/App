import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_labels.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';
import '../application/chat_providers.dart';
import '../domain/message.dart';
import 'widgets/chat_identity.dart';

/// Búsqueda de palabras completas dentro de una conversación.
class ChatSearchScreen extends ConsumerStatefulWidget {
  const ChatSearchScreen({super.key, required this.chatId});

  final String chatId;

  @override
  ConsumerState<ChatSearchScreen> createState() => _ChatSearchScreenState();
}

class _ChatSearchScreenState extends ConsumerState<ChatSearchScreen> {
  Timer? _timer;
  String _query = '';
  bool _loading = false;
  String? _error;
  List<Message> _results = const [];

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _timer?.cancel();
    setState(() {
      _query = value.trim();
      _loading = _query.isNotEmpty;
      if (_query.isEmpty) _results = const [];
    });
    if (_query.isEmpty) return;
    _timer = Timer(const Duration(milliseconds: 400), () => _search(_query));
  }

  Future<void> _search(String query) async {
    final uid = ref.read(currentUidProvider);
    final result = await ref
        .read(messageRepositoryProvider)
        .search(widget.chatId, query);
    if (!mounted || query != _query) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Ok(:final value):
          _error = null;
          _results = [
            for (final m in value)
              if (m.isVisibleTo(uid) && !m.deletedForAll) m,
          ];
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
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: AppSpacing.lg),
          child: AppSearchField(
            hint: 'Buscar mensajes',
            autofocus: true,
            onChanged: _onChanged,
          ),
        ),
        bottom: _loading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: ResponsiveCenter(
        child: switch ((_query.isEmpty, _error)) {
          (true, _) => const EmptyState(
            icon: Icons.manage_search_rounded,
            title: 'Busca en esta conversación',
            message: 'Escribe una o más palabras completas.',
          ),
          (false, final String error) => ErrorState(
            message: error,
            onRetry: () => _onChanged(_query),
          ),
          _ when _results.isEmpty && !_loading => EmptyState(
            icon: Icons.search_off_rounded,
            title: 'Sin resultados',
            message: 'Ningún mensaje contiene «$_query».',
          ),
          _ => ListView.separated(
            itemCount: _results.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final m = _results[i];
              final at = m.createdAt;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.xs,
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: UserName(
                        m.senderId,
                        myUid: uid,
                        style: text.labelLarge!.copyWith(color: AppColors.lime),
                      ),
                    ),
                    if (at != null)
                      Text(
                        '${DateLabels.chatListTime(at, DateTime.now())}'
                        '${DateLabels.daysAgo(at, DateTime.now()) == 0 ? '' : ' · ${DateLabels.time(at)}'}',
                        style: text.labelSmall!.copyWith(
                          color: AppColors.greyLight,
                        ),
                      ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(m.text ?? m.preview, style: text.bodyMedium),
                ),
              );
            },
          ),
        },
      ),
    );
  }
}
