import { FieldValue } from 'firebase-admin/firestore';
import { onDocumentCreated, onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { logger } from 'firebase-functions/v2';

import { db, storage } from './admin';

interface MessageData {
  senderId?: string;
  type?: string;
  text?: string | null;
  enc?: string;
  deletedForAll?: boolean;
  attachment?: { storagePath?: string; name?: string; durationMs?: number } | null;
}

/** Misma vista previa que el cliente (`messagePreview` en Dart). */
export function previewOf(m: MessageData): string {
  if (m.deletedForAll) return 'Mensaje eliminado';
  // Con cifrado de extremo a extremo el servidor no puede ver el texto.
  const text = m.enc && m.enc !== 'none' ? '' : (m.text ?? '');
  const oneLine = text.replace(/\s+/g, ' ').trim();
  const short = oneLine.length <= 80 ? oneLine : `${oneLine.slice(0, 79)}…`;
  switch (m.type) {
    case 'image': return short ? `📷 ${short}` : '📷 Foto';
    case 'file': return `📎 ${m.attachment?.name ?? 'Archivo'}`;
    case 'voice': {
      const ms = m.attachment?.durationMs;
      if (!ms) return '🎤 Mensaje de voz';
      const total = Math.floor(ms / 1000);
      return `🎤 Mensaje de voz (${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')})`;
    }
    default: return short;
  }
}

/**
 * Nuevo mensaje: incrementa el contador de no leídos de los demás miembros.
 * Los clientes no pueden hacerlo (las reglas solo les dejan poner el suyo a 0).
 */
export const onMessageCreated = onDocumentCreated('chats/{chatId}/messages/{messageId}', async (event) => {
  const message = event.data?.data() as MessageData | undefined;
  // Los avisos de sistema no cuentan como no leídos.
  if (!message?.senderId || message.type === 'system') return;
  const chatRef = db().doc(`chats/${event.params.chatId}`);
  const chat = await chatRef.get();
  const members = (chat.get('members') as string[] | undefined) ?? [];
  const updates: Record<string, FieldValue> = {};
  for (const uid of members) {
    if (uid !== message.senderId) updates[`unread.${uid}`] = FieldValue.increment(1);
  }
  if (Object.keys(updates).length > 0) await chatRef.update(updates);
});

/**
 * Edición o eliminación para todos: actualiza la vista previa del chat (sin
 * reordenar la lista) y borra el archivo adjunto de Storage. Así también
 * funciona cuando elimina un administrador que no subió el archivo.
 */
export const onMessageUpdated = onDocumentUpdated('chats/{chatId}/messages/{messageId}', async (event) => {
  const before = event.data?.before.data() as MessageData | undefined;
  const after = event.data?.after.data() as MessageData | undefined;
  if (!before || !after) return;
  const deleted = !before.deletedForAll && after.deletedForAll === true;
  const edited = !after.deletedForAll && before.text !== after.text;
  if (!deleted && !edited) return;

  const path = before.attachment?.storagePath;
  if (deleted && path && path.startsWith(`chats/${event.params.chatId}/`)) {
    try {
      await storage().bucket().file(path).delete({ ignoreNotFound: true });
    } catch (e) {
      logger.warn('No se pudo borrar el adjunto', { path, error: String(e) });
    }
  }

  const chatRef = db().doc(`chats/${event.params.chatId}`);
  await db().runTransaction(async (tx) => {
    const chat = await tx.get(chatRef);
    if (chat.get('lastMessage.id') !== event.params.messageId) return;
    tx.update(chatRef, { 'lastMessage.preview': previewOf(after) });
  });
});
