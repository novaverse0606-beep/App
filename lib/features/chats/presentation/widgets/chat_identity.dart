import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/widgets.dart';
import '../../../presence/application/presence_providers.dart';
import '../../../profile/application/profile_providers.dart';
import '../../../profile/domain/app_user.dart';
import '../../domain/chat.dart';

/// Cómo se presenta un chat: en los directos, con los datos del otro usuario.
class ChatIdentity {
  const ChatIdentity({
    required this.title,
    required this.initials,
    this.photoUrl,
    this.icon,
    this.peerUid,
  });

  final String title;
  final String initials;
  final String? photoUrl;
  final IconData? icon;

  /// En chats directos, el otro participante.
  final String? peerUid;

  static ChatIdentity resolve(WidgetRef ref, Chat chat, String myUid) {
    final peer = chat.otherMemberId(myUid);
    if (peer != null) {
      final user = ref.watch(userProvider(peer)).value;
      return ChatIdentity(
        title: user?.displayName ?? (user == null ? '…' : 'Usuario'),
        initials: user?.initials ?? '',
        photoUrl: user?.photoUrl,
        peerUid: peer,
      );
    }
    final title = chat.title ?? 'Grupo';
    return ChatIdentity(
      title: title,
      initials: title.isEmpty ? '#' : title.characters.first.toUpperCase(),
      photoUrl: chat.photoUrl,
      icon: chat.photoUrl == null
          ? (chat.type == ChatType.channel
                ? Icons.campaign_rounded
                : Icons.groups_rounded)
          : null,
    );
  }
}

/// Avatar de un chat con el punto de "en línea" del otro usuario.
class ChatAvatar extends ConsumerWidget {
  const ChatAvatar({super.key, required this.identity, this.size = 52});

  final ChatIdentity identity;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final peer = identity.peerUid;
    final online =
        peer != null &&
        (ref.watch(presenceProvider(peer)).value?.online ?? false);
    return UserAvatar(
      initials: identity.initials,
      photoUrl: identity.photoUrl,
      icon: identity.icon,
      size: size,
      online: online,
    );
  }
}

/// Nombre visible de un usuario (para remitentes en grupos y respuestas).
class UserName extends ConsumerWidget {
  const UserName(this.uid, {super.key, this.style, this.myUid});

  final String uid;
  final String? myUid;
  final TextStyle? style;

  static String of(AppUser? user, {bool isMe = false}) =>
      isMe ? 'Tú' : (user?.displayName ?? '…');

  @override
  Widget build(BuildContext context, WidgetRef ref) => Text(
    of(ref.watch(userProvider(uid)).value, isMe: uid == myUid),
    style: style,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}
