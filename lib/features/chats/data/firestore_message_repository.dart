import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/result.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/security/message_cipher.dart';
import '../../../core/utils/search_keys.dart';
import '../../media/domain/media_repository.dart';
import '../domain/message.dart';
import '../domain/message_repository.dart';
import 'message_mapper.dart';

class FirestoreMessageRepository implements MessageRepository {
  FirestoreMessageRepository(
    this._db,
    this._media, [
    this._cipher = const PlaintextCipher(),
  ]);

  final FirebaseFirestore _db;
  final MediaRepository _media;
  final MessageCipher _cipher;

  CollectionReference<Map<String, Object?>> _messages(String chatId) =>
      _db.collection(FirestorePaths.messages(chatId));

  Future<Message> _read(
    String chatId,
    DocumentSnapshot<Map<String, Object?>> doc,
  ) async {
    final data = Map<String, Object?>.of(doc.data()!);
    final text = data['text'];
    if (text is String && FirestoreRead.string(data['enc'], 'none') != 'none') {
      data['text'] = await _cipher.decrypt(text, chatId: chatId);
    }
    return MessageMapper.fromFirestore(
      doc.id,
      chatId,
      data,
      isPending: doc.metadata.hasPendingWrites,
    );
  }

  @override
  Stream<List<Message>> watchMessages(String chatId, {int limit = 50}) =>
      _messages(chatId)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots(includeMetadataChanges: true)
          .asyncMap(
            (snap) =>
                Future.wait([for (final d in snap.docs) _read(chatId, d)]),
          );

  @override
  Stream<Message?> watchMessage(String chatId, String messageId) =>
      _messages(chatId)
          .doc(messageId)
          .snapshots()
          .asyncMap((d) async => d.exists ? _read(chatId, d) : null);

  @override
  Future<Result<String>> send(String senderUid, OutgoingMessage message) =>
      guard(() async {
        final text = message.text?.trim();
        final ref = _messages(message.chatId).doc();
        final plaintext = text == null || text.isEmpty ? null : text;
        final encrypted = plaintext == null
            ? null
            : await _cipher.encrypt(plaintext, chatId: message.chatId);
        // Con E2EE el servidor no puede indexar: no se guardan palabras clave.
        final keywords = plaintext != null && _cipher.scheme == 'none'
            ? SearchKeys.keywords(plaintext)
            : const <String>[];

        final batch = _db.batch()
          ..set(
            ref,
            MessageMapper.toFirestore(
              senderId: senderUid,
              message: message,
              encryptedText: encrypted,
              encryption: _cipher.scheme,
              keywords: keywords,
            ),
          )
          ..update(_db.doc(FirestorePaths.chat(message.chatId)), {
            'lastMessage': {
              'id': ref.id,
              'senderId': senderUid,
              'type': message.type.name,
              // Con E2EE la vista previa no puede revelar el contenido.
              'preview': _cipher.scheme == 'none'
                  ? message.preview
                  : messagePreview(message.type, null),
              'createdAt': FieldValue.serverTimestamp(),
            },
            'lastMessageAt': FieldValue.serverTimestamp(),
            // Quien envía ya "leyó" la conversación hasta aquí.
            'memberState.$senderUid.readAt': FieldValue.serverTimestamp(),
            'memberState.$senderUid.deliveredAt': FieldValue.serverTimestamp(),
            'typing.$senderUid': FieldValue.delete(),
          });
        await batch.commit();
        return ref.id;
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> edit(String chatId, String messageId, String newText) =>
      guard(() async {
        final text = newText.trim();
        await _messages(chatId).doc(messageId).update({
          'text': await _cipher.encrypt(text, chatId: chatId),
          'editedAt': FieldValue.serverTimestamp(),
          'keywords': _cipher.scheme == 'none'
              ? SearchKeys.keywords(text)
              : const <String>[],
        });
      }, mapError: mapFirebaseError);

  @override
  Future<Result<void>> deleteForEveryone(String chatId, String messageId) =>
      // El archivo adjunto lo borra la Function `onMessageUpdated`, que
      // también puede hacerlo cuando elimina un administrador.
      guard(
        () => _messages(chatId).doc(messageId).update({
          'deletedForAll': true,
          'text': null,
          'attachment': null,
          'keywords': const <String>[],
          'reactions': const <String, String>{},
        }),
        mapError: mapFirebaseError,
      );

  @override
  Future<Result<void>> deleteForMe(
    String chatId,
    String messageId,
    String uid,
  ) => guard(
    () => _messages(chatId).doc(messageId).update({
      'deletedFor': FieldValue.arrayUnion([uid]),
    }),
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<void>> react(
    String chatId,
    String messageId,
    String uid,
    String? emoji,
  ) => guard(
    () =>
        _messages(chatId)
            .doc(messageId)
            .update({'reactions.$uid': emoji ?? FieldValue.delete()}),
    mapError: mapFirebaseError,
  );

  @override
  Future<Result<void>> forward(
    String senderUid,
    Message original,
    List<String> targetChatIds,
  ) => guard(() async {
    final origin =
        original.forwardedFrom ??
        ForwardReference(
          chatId: original.chatId,
          messageId: original.id,
          senderId: original.senderId,
        );
    for (final chatId in targetChatIds) {
      var attachment = original.attachment;
      if (attachment != null) {
        // Las reglas exigen que el archivo esté en la carpeta del chat destino.
        final copied = await _media.copy(
          fromPath: attachment.storagePath,
          toPath: _forwardPath(attachment.storagePath, chatId),
          mimeType: attachment.mimeType,
        );
        final file = switch (copied) {
          Ok(:final value) => value,
          Err(:final failure) => throw failure,
        };
        attachment = MessageAttachment(
          url: file.url,
          storagePath: file.storagePath,
          mimeType: attachment.mimeType,
          sizeBytes: attachment.sizeBytes,
          name: attachment.name,
          width: attachment.width,
          height: attachment.height,
          durationMs: attachment.durationMs,
          waveform: attachment.waveform,
        );
      }
      final sent = await send(
        senderUid,
        OutgoingMessage(
          chatId: chatId,
          type: original.type,
          text: original.text,
          attachment: attachment,
          forwardedFrom: origin,
        ),
      );
      if (sent case Err(:final failure)) throw failure;
    }
  }, mapError: mapFirebaseError);

  /// `chats/A/images/x.jpg` → `chats/B/images/fwd_<ts>_x.jpg`.
  static String _forwardPath(String path, String targetChatId) {
    final parts = path.split('/');
    final folder = parts.length >= 3 ? parts[2] : 'files';
    final name = parts.last;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return 'chats/$targetChatId/$folder/fwd_${stamp}_$name';
  }

  @override
  Future<Result<void>> setStarred(
    String uid,
    Message message, {
    required bool starred,
  }) => guard(() async {
    final ref = _db.doc('${FirestorePaths.starred(uid)}/${message.id}');
    if (starred) {
      await ref.set({
        'chatId': message.chatId,
        'starredAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.delete();
    }
  }, mapError: mapFirebaseError);

  @override
  Stream<Set<String>> watchStarredIds(String uid) => _db
      .collection(FirestorePaths.starred(uid))
      .snapshots()
      .map((snap) => {for (final d in snap.docs) d.id});

  @override
  Future<Result<List<StarredMessage>>> starredMessages(String uid) =>
      guard(() async {
        final snap = await _db
            .collection(FirestorePaths.starred(uid))
            .orderBy('starredAt', descending: true)
            .limit(200)
            .get();
        final results = await Future.wait([
          for (final d in snap.docs) _loadStarred(uid, d.id, d.data()),
        ]);
        return results.whereType<StarredMessage>().toList();
      }, mapError: mapFirebaseError);

  Future<StarredMessage?> _loadStarred(
    String uid,
    String messageId,
    Map<String, Object?> data,
  ) async {
    final chatId = FirestoreRead.string(data['chatId']);
    try {
      final doc = await _messages(chatId).doc(messageId).get();
      if (!doc.exists) return null;
      final message = await _read(chatId, doc);
      if (message.deletedForAll || !message.isVisibleTo(uid)) return null;
      return StarredMessage(
        message: message,
        starredAt: FirestoreRead.date(data['starredAt']),
      );
    } on FirebaseException {
      // Ya no es miembro del chat: se omite.
      return null;
    }
  }

  @override
  Future<Result<List<Message>>> search(String chatId, String query) =>
      guard(() async {
        final words = SearchKeys.keywords(query);
        if (words.isEmpty) return const <Message>[];
        // Un solo `array-contains` por consulta: la palabra más larga
        // (la más selectiva); el resto se filtra en el cliente.
        final sorted = [...words]..sort((a, b) => b.length.compareTo(a.length));
        final snap = await _messages(chatId)
            .where('keywords', arrayContains: sorted.first)
            .orderBy('createdAt', descending: true)
            .limit(100)
            .get();
        final matches = snap.docs.where((d) {
          final keys = FirestoreRead.stringList(d.data()['keywords']);
          return words.every(keys.contains);
        });
        return Future.wait([for (final d in matches) _read(chatId, d)]);
      }, mapError: mapFirebaseError);
}
