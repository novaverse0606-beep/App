import { FieldValue } from 'firebase-admin/firestore';
import { onDocumentCreated, onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { logger } from 'firebase-functions/v2';

import { db, storage } from './admin';
import { addActivity, displayName, removeActivity, sendPush } from './notifications';

interface MessageData {
  senderId?: string;
  type?: string;
  text?: string | null;
  enc?: string;
  deletedForAll?: boolean;
  attachment?: { storagePath?: string; name?: string; durationMs?: number } | null;
  replyTo?: { senderId?: string; storyId?: string } | null;
  reactions?: Record<string, string>;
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
 * Nuevo mensaje: incrementa el contador de no leídos de los demás miembros
 * (los clientes no pueden: las reglas solo les dejan poner el suyo a 0),
 * envía el push y, si responde a una historia, avisa en Actividad.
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

  const { chatId, messageId } = event.params;
  const recipients = members.filter((u) => u !== message.senderId);
  const type = (chat.get('type') as string | undefined) ?? 'direct';
  const title = chat.get('title') as string | undefined;
  const sender = await displayName(message.senderId);
  const encrypted = !!message.enc && message.enc !== 'none';
  await sendPush(recipients, {
    kind: type === 'direct' ? 'messages' : 'groups',
    title: type === 'direct' ? sender : type === 'channel' ? (title || 'Canal') : `${sender} · ${title || 'Grupo'}`,
    body: encrypted ? '' : previewOf(message),
    privateBody: 'Nuevo mensaje',
    chatId,
    tag: chatId,
    data: { type: 'message', chatId, messageId, actorId: message.senderId },
  });

  // Respuesta a una historia: aviso para su autor.
  const storyId = message.replyTo?.storyId;
  const author = message.replyTo?.senderId;
  if (storyId && author && author !== message.senderId && members.includes(author)) {
    await addActivity(author, `story_reply_${messageId}`, {
      type: 'story_reply', actorId: message.senderId, chatId, messageId, storyId,
      preview: encrypted ? undefined : previewOf(message),
    });
  }
});

/** Reacciones nuevas o cambiadas: Actividad y push para el autor. */
async function notifyReactions(chatId: string, messageId: string, before: MessageData, after: MessageData) {
  const author = after.senderId;
  if (!author || after.type === 'system') return;
  const b = before.reactions ?? {};
  const a = after.reactions ?? {};
  const removed = Object.keys(b).filter((u) => !(u in a) && u !== author);
  const changed = Object.entries(a).filter(([u, emoji]) => u !== author && b[u] !== emoji);
  await Promise.all(removed.map((u) => removeActivity(author, `reaction_${messageId}_${u}`)));
  const preview = after.deletedForAll || (after.enc && after.enc !== 'none') ? undefined : previewOf(after);
  for (const [uid, emoji] of changed) {
    await addActivity(author, `reaction_${messageId}_${uid}`, {
      type: 'reaction', actorId: uid, chatId, messageId, emoji, preview,
    });
    const name = await displayName(uid);
    const base = `${name} reaccionó ${emoji} a tu mensaje`;
    await sendPush([author], {
      kind: 'activity', title: 'Zync', body: preview ? `${base}: ${preview}` : base, privateBody: base,
      chatId, tag: `reaction_${messageId}`,
      data: { type: 'reaction', chatId, messageId, actorId: uid },
    });
  }
}

/**
 * Reacciones: avisan al autor (Actividad y push).
 * Edición o eliminación para todos: actualiza la vista previa del chat (sin
 * reordenar la lista) y borra el archivo adjunto de Storage. Así también
 * funciona cuando elimina un administrador que no subió el archivo.
 */
export const onMessageUpdated = onDocumentUpdated('chats/{chatId}/messages/{messageId}', async (event) => {
  const before = event.data?.before.data() as MessageData | undefined;
  const after = event.data?.after.data() as MessageData | undefined;
  if (!before || !after) return;
  await notifyReactions(event.params.chatId, event.params.messageId, before, after);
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
