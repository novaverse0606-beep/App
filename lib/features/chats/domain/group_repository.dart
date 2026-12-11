import 'dart:io';

import '../../../core/errors/result.dart';
import 'chat.dart';

/// Datos de un grupo o canal nuevo.
class NewGroup {
  const NewGroup({
    required this.type,
    required this.title,
    this.description,
    this.memberIds = const [],
    this.photo,
    this.isPublic = false,
  }) : assert(type != ChatType.direct);

  final ChatType type;
  final String title;
  final String? description;

  /// Miembros iniciales (sin contar al creador).
  final List<String> memberIds;
  final File? photo;

  /// Solo canales.
  final bool isPublic;

  static const maxTitle = 64;
  static const maxDescription = 500;
}

/// Gestión de grupos y canales. Cada cambio guarda `updatedBy` para que la
/// Cloud Function `onChatWritten` registre quién lo hizo en el chat.
abstract interface class GroupRepository {
  Future<Result<String>> create(String uid, NewGroup group);

  /// Solo administradores.
  Future<Result<void>> updateInfo(
    String uid,
    Chat chat, {
    required String title,
    String? description,
    File? photo,
    bool removePhoto = false,
    bool? isPublic,
  });

  Future<Result<void>> addMembers(String uid, Chat chat, List<String> uids);

  Future<Result<void>> removeMember(String uid, Chat chat, String member);

  Future<Result<void>> setAdmin(
    String uid,
    Chat chat,
    String member, {
    required bool admin,
  });

  /// Si [uid] es el único administrador, antes nombra administrador al
  /// miembro más antiguo para que el grupo no quede sin gestión.
  Future<Result<void>> leave(String uid, Chat chat);

  /// Unirse a un canal público.
  Future<Result<void>> join(String uid, Chat chat);

  Future<Result<List<Chat>>> searchPublicChannels(String query);
}
