import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ai_core/presentation/ai_chat_permission_tile.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/application/session.dart';
import '../../../presence/application/presence_providers.dart';
import '../../../profile/application/profile_providers.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat.dart';
import '../widgets/chat_identity.dart';

enum _MemberAction { profile, message, makeAdmin, removeAdmin, remove }

/// Información de un grupo o canal: descripción, miembros y gestión.
class ChatInfoScreen extends ConsumerWidget {
  const ChatInfoScreen({super.key, required this.chatId});

  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatAsync = ref.watch(chatProvider(chatId));
    final uid = ref.watch(currentUidProvider);
    return chatAsync.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          message: 'No se pudo cargar la información.',
          onRetry: () => ref.invalidate(chatProvider(chatId)),
        ),
      ),
      data: (chat) {
        if (chat == null || (!chat.isMember(uid) && !chat.canJoin(uid))) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'No disponible',
              message: 'Este chat no existe o ya no formas parte de él.',
            ),
          );
        }
        return _InfoView(chat: chat, myUid: uid);
      },
    );
  }
}

class _InfoView extends ConsumerStatefulWidget {
  const _InfoView({required this.chat, required this.myUid});

  final Chat chat;
  final String myUid;

  @override
  ConsumerState<_InfoView> createState() => _InfoViewState();
}

class _InfoViewState extends ConsumerState<_InfoView> {
  bool _busy = false;

  Chat get chat => widget.chat;
  String get me => widget.myUid;
  bool get _isChannel => chat.type == ChatType.channel;
  String get _noun => _isChannel ? 'canal' : 'grupo';

  Future<void> _run(Future<Result<void>> action, {String? success}) async {
    setState(() => _busy = true);
    final result = await action;
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Ok():
        if (success != null) context.showSnack(success);
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  Future<void> _leave() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Salir del $_noun',
      message: chat.admins.length == 1 && chat.isAdmin(me)
          ? 'Eres el único administrador: otro miembro pasará a serlo.'
          : 'Dejarás de recibir sus mensajes.',
      confirmLabel: 'Salir',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final result = await ref.read(groupRepositoryProvider).leave(me, chat);
    if (!mounted) return;
    switch (result) {
      case Ok():
        context.go(AppRoutes.chats);
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  Future<void> _openDirect(String uid) async {
    final result = await ref
        .read(chatRepositoryProvider)
        .openDirectChat(me, uid);
    if (!mounted) return;
    switch (result) {
      case Ok(:final value):
        unawaited(context.push(AppRoutes.chat(value)));
      case Err(:final failure):
        context.showFailure(failure);
    }
  }

  Future<void> _memberMenu(String uid) async {
    if (uid == me) {
      unawaited(context.push(AppRoutes.user(uid)));
      return;
    }
    final name = ref.read(userProvider(uid)).value?.displayName ?? 'Miembro';
    final admin = chat.isAdmin(uid);
    final manage = chat.canManage(me);
    final action = await showActionSheet<_MemberAction>(
      context,
      title: name,
      actions: [
        const SheetAction(
          value: _MemberAction.profile,
          label: 'Ver perfil',
          icon: Icons.person_outline_rounded,
        ),
        const SheetAction(
          value: _MemberAction.message,
          label: 'Enviar mensaje',
          icon: Icons.chat_bubble_outline_rounded,
        ),
        if (manage && !admin)
          const SheetAction(
            value: _MemberAction.makeAdmin,
            label: 'Nombrar administrador',
            icon: Icons.shield_outlined,
          ),
        if (manage && admin)
          const SheetAction(
            value: _MemberAction.removeAdmin,
            label: 'Quitar como administrador',
            icon: Icons.remove_moderator_outlined,
          ),
        if (manage)
          SheetAction(
            value: _MemberAction.remove,
            label: 'Eliminar del $_noun',
            icon: Icons.person_remove_outlined,
            destructive: true,
          ),
      ],
    );
    if (!mounted || action == null) return;
    final repo = ref.read(groupRepositoryProvider);
    switch (action) {
      case _MemberAction.profile:
        await context.push(AppRoutes.user(uid));
      case _MemberAction.message:
        await _openDirect(uid);
      case _MemberAction.makeAdmin:
        await _run(
          repo.setAdmin(me, chat, uid, admin: true),
          success: '$name ahora es administrador',
        );
      case _MemberAction.removeAdmin:
        await _run(repo.setAdmin(me, chat, uid, admin: false));
      case _MemberAction.remove:
        final ok = await showConfirmDialog(
          context,
          title: 'Eliminar a $name',
          message: 'Dejará de ver los mensajes nuevos del $_noun.',
          confirmLabel: 'Eliminar',
          destructive: true,
        );
        if (ok) await _run(repo.removeMember(me, chat, uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final identity = ChatIdentity.resolve(ref, chat, me);
    final manage = chat.canManage(me);
    final member = chat.isMember(me);
    // Administradores primero, luego el resto; el usuario actual arriba.
    final members = [...chat.members]
      ..sort((a, b) {
        if (a == me) return -1;
        if (b == me) return 1;
        final byAdmin = (chat.isAdmin(b) ? 1 : 0) - (chat.isAdmin(a) ? 1 : 0);
        return byAdmin;
      });
    final count = chat.members.length;
    final countLabel = _isChannel
        ? '$count suscriptor${count == 1 ? '' : 'es'}'
        : '$count miembro${count == 1 ? '' : 's'}';
    return Scaffold(
      appBar: AppBar(
        title: Text('Info. del $_noun'),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
        actions: [
          if (manage)
            IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push(AppRoutes.editGroup(chat.id)),
            ),
        ],
      ),
      body: ResponsiveCenter(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
          children: [
            Center(child: ChatAvatar(identity: identity, size: 112)),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Text(
                identity.title,
                style: text.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              [
                if (_isChannel)
                  chat.isPublic ? 'Canal público' : 'Canal privado'
                else
                  'Grupo',
                countLabel,
              ].join(' · '),
              style: text.bodyMedium!.copyWith(color: AppColors.greyLight),
              textAlign: TextAlign.center,
            ),
            if (chat.description case final d? when d.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Text(
                  d,
                  style: text.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            if (!member)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: AppButton(
                  label: 'Unirse al canal',
                  icon: Icons.add_rounded,
                  isLoading: _busy,
                  onPressed: () => _run(
                    ref.read(groupRepositoryProvider).join(me, chat),
                    success: 'Te uniste al canal',
                  ),
                ),
              ),
            SectionHeader(
              _isChannel && !manage ? 'Administradores' : countLabel,
            ),
            if (manage)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                ),
                leading: const CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.lime,
                  child: Icon(
                    Icons.person_add_alt_1_rounded,
                    color: AppColors.black,
                  ),
                ),
                title: Text(
                  _isChannel ? 'Añadir suscriptores' : 'Añadir miembros',
                ),
                onTap: () => context.push(AppRoutes.addMembers(chat.id)),
              ),
            for (final uid in members)
              // En canales, los suscriptores no ven la lista completa.
              if (!_isChannel || manage || chat.isAdmin(uid))
                _MemberTile(
                  uid: uid,
                  myUid: me,
                  isAdmin: chat.isAdmin(uid),
                  onTap: () => _memberMenu(uid),
                ),
            const SizedBox(height: AppSpacing.lg),
            if (member && !_isChannel) AiChatPermissionTile(chatId: chat.id),
            if (member)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                ),
                leading: const Icon(
                  Icons.logout_rounded,
                  color: AppColors.danger,
                ),
                title: Text(
                  'Salir del $_noun',
                  style: const TextStyle(color: AppColors.danger),
                ),
                onTap: _busy ? null : _leave,
              ),
          ],
        ),
      ),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({
    required this.uid,
    required this.myUid,
    required this.isAdmin,
    required this.onTap,
  });

  final String uid;
  final String myUid;
  final bool isAdmin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider(uid)).value;
    final online = ref.watch(presenceProvider(uid)).value?.online ?? false;
    final text = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      leading: UserAvatar(
        initials: user?.initials ?? '',
        photoUrl: user?.photoUrl,
        online: online && uid != myUid,
      ),
      title: Text(
        uid == myUid ? 'Tú' : (user?.displayName ?? '…'),
        style: text.titleMedium,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: user == null
          ? null
          : Text(
              '@${user.username}',
              style: text.bodyMedium!.copyWith(color: AppColors.greyLight),
            ),
      trailing: isAdmin
          ? Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppColors.lime),
              ),
              child: Text(
                'Admin',
                style: text.labelSmall!.copyWith(color: AppColors.lime),
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}
