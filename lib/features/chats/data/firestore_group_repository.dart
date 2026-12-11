import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/search_keys.dart';
import '../../media/domain/media_repository.dart';
import '../application/attachment_picker.dart';
import '../domain/chat.dart';
import '../domain/group_repository.dart';
import 'chat_mapper.dart';

class FirestoreGroupRepository implements GroupRepository {
  FirestoreGroupRepository(this._db, this._media);

  final FirebaseFirestore _db;
  final MediaRepository _media;

  DocumentReference<Map<String, Object?>> _chat(String chatId) =>
      _db.doc(FirestorePaths.chat(chatId));

  static String _title(String raw) {
    final t = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.isEmpty) throw const ValidationFailure('Escribe un nombre.');
    if (t.length > NewGroup.maxTitle) {
      throw const ValidationFailure('El nombre es demasiado largo.');
    }
    return t;
  }

  static String? _description(String? raw) {
    final d = raw?.trim();
    if (d == null || d.isEmpty) return null;
    if (d.length > NewGroup.maxDescription) {
      throw const ValidationFailure('La descripción es demasiado larga.');
    }
    return d;
  }

  static List<String> _searchKeys(String title, bool isPublic) =>
      isPublic ? SearchKeys.prefixes([title]).take(300).toList() : <String>[];

  Future<String> _uploadPhoto(String chatId, File photo) async {
    final name = photo.path.split(RegExp(r'[/\\]')).last;
    final ext = name.contains('.') ? name.split('.').last : 'jpg';
    final result = await _media.upload(
      file: photo,
      storagePath: StoragePaths.groupPhoto(
        chatId,
        '${DateTime.now().millisecondsSinceEpoch}.$ext',
      ),
      mimeType: mimeTypeFor(name, fallback: 'image/jpeg'),
    );
    return switch (result) {
      Ok(:final value) => value.url,
      Err(:final failure) => throw failure,
    };
  }

  @override
  Future<Result<String>> create(String uid, NewGroup group) => guard(() async {
    final title = _title(group.title);
    final isChannel = group.type == ChatType.channel;
    final isPublic = isChannel && group.isPublic;
    final members = {uid, ...group.memberIds}.toList();
    if (members.length > Chat.maxGroupMembers) {
      throw const ValidationFailure(
        'Puedes añadir hasta ${Chat.maxGroupMembers} miembros al crear.',
      );
    }
    if (!isChannel && members.length < 2) {
      throw const ValidationFailure('Elige al menos un miembro.');
    }
    final ref = _db.collection(FirestorePaths.chats).doc();
    await ref.set({
      'type': group.type.name,
      'members': members,
      'admins': [uid],
      'title': title,
      'photoUrl': null,
      'description': _description(group.description),
      'isPublic': isPublic,
      'searchKeys': _searchKeys(title, isPublic),
      'createdBy': uid,
      'updatedBy': uid,
      'createdAt': writeDate(null),
      'lastMessage': null,
      'lastMessageAt': writeDate(null),
      'memberState': <String, Object?>{},
      'typing': <String, Object?>{},
      'unread': <String, Object?>{},
      'pinnedMessageIds': <String>[],
    });
    // La foto se sube después: las reglas de Storage exigen que el chat
    // exista y que quien sube sea administrador.
    if (group.photo case final photo?) {
      final url = await _uploadPhoto(ref.id, photo);
      await ref.update({'photoUrl': url, 'updatedBy': uid});
    }
    return ref.id;
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> updateInfo(
    String uid,
    Chat chat, {
    required String title,
    String? description,
    File? photo,
    bool removePhoto = false,
    bool? isPublic,
  }) => guard(() async {
    if (!chat.canManage(uid)) {
      throw const PermissionFailure('Solo los administradores pueden editar.');
    }
    final cleanTitle = _title(title);
    final public = chat.type == ChatType.channel && (isPublic ?? chat.isPublic);
    final updates = <String, Object?>{
      'title': cleanTitle,
      'description': _description(description),
      'isPublic': public,
      'searchKeys': _searchKeys(cleanTitle, public),
      'updatedBy': uid,
    };
    if (photo != null) {
      updates['photoUrl'] = await _uploadPhoto(chat.id, photo);
    } else if (removePhoto) {
      updates['photoUrl'] = null;
    }
    await _chat(chat.id).update(updates);
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> addMembers(String uid, Chat chat, List<String> uids) =>
      guard(() async {
        if (!chat.canManage(uid)) {
          throw const PermissionFailure(
            'Solo los administradores pueden añadir miembros.',
          );
        }
        final fresh = uids.where((u) => !chat.members.contains(u)).toSet();
        if (fresh.isEmpty) return;
        if (chat.members.length + fresh.length > chat.maxMembers) {
          throw ValidationFailure('El límite es de ${chat.maxMembers}.');
        }
        await _chat(chat.id).update({
          'members': FieldValue.arrayUnion(fresh.toList()),
          'updatedBy': uid,
        });
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> removeMember(String uid, Chat chat, String member) =>
      guard(() async {
        if (!chat.canManage(uid) || member == uid) {
          throw const PermissionFailure('No puedes eliminar a este miembro.');
        }
        await _chat(chat.id).update({
          'members': FieldValue.arrayRemove([member]),
          'admins': FieldValue.arrayRemove([member]),
          'updatedBy': uid,
        });
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> setAdmin(
    String uid,
    Chat chat,
    String member, {
    required bool admin,
  }) => guard(() async {
    if (!chat.canManage(uid) || !chat.members.contains(member)) {
      throw const PermissionFailure('No puedes cambiar este permiso.');
    }
    if (!admin && chat.admins.length == 1 && chat.isAdmin(member)) {
      throw const ValidationFailure('Debe quedar al menos un administrador.');
    }
    await _chat(chat.id).update({
      'admins': admin
          ? FieldValue.arrayUnion([member])
          : FieldValue.arrayRemove([member]),
      'updatedBy': uid,
    });
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> leave(String uid, Chat chat) => guard(() async {
    final others = chat.members.where((m) => m != uid).toList();
    final soleAdmin = chat.admins.length == 1 && chat.isAdmin(uid);
    if (soleAdmin && others.isNotEmpty) {
      // Regla de administrador: se sale y cede la gestión en una escritura.
      await _chat(chat.id).update({
        'members': others,
        'admins': [others.first],
        'updatedBy': uid,
      });
      return;
    }
    await _chat(chat.id).update({
      'members': FieldValue.arrayRemove([uid]),
      'admins': FieldValue.arrayRemove([uid]),
      'updatedBy': uid,
    });
  }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> join(String uid, Chat chat) => guard(() async {
    if (!chat.canJoin(uid)) {
      throw const PermissionFailure('No puedes unirte a este chat.');
    }
    await _chat(chat.id).update({
      'members': FieldValue.arrayUnion([uid]),
      'updatedBy': uid,
    });
  }, mapError: mapFirebaseError);

  @override
  Future<Result<List<Chat>>> searchPublicChannels(String query) =>
      guard(() async {
        final words = SearchKeys.normalize(query)
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .map((w) => w.length > 15 ? w.substring(0, 15) : w)
            .toList();
        if (words.isEmpty) return const <Chat>[];
        words.sort((a, b) => b.length.compareTo(a.length));
        final snap = await _db
            .collection(FirestorePaths.chats)
            .where('type', isEqualTo: ChatType.channel.name)
            .where('isPublic', isEqualTo: true)
            .where('searchKeys', arrayContains: words.first)
            .limit(30)
            .get();
        return [
          for (final d in snap.docs)
            if (words.every(
              (w) =>
                  FirestoreRead.stringList(d.data()['searchKeys']).contains(w),
            ))
              ChatMapper.fromFirestore(d.id, d.data()),
        ]..sort((a, b) => b.members.length.compareTo(a.members.length));
      }, mapError: mapFirebaseError);
}
