import { rtdb } from './admin';

/**
 * Cambios para `chatMembers/{chatId}` en Realtime Database: `true` para
 * quien entra y `null` (borrar) para quien sale. Devuelve también las
 * marcas de "escribiendo" de quien sale, para que no queden colgadas.
 */
export function memberUpdates(chatId: string, before: string[], after: string[]): Record<string, true | null> {
  const updates: Record<string, true | null> = {};
  const now = new Set(after);
  for (const uid of after) if (!before.includes(uid)) updates[`chatMembers/${chatId}/${uid}`] = true;
  for (const uid of before) {
    if (now.has(uid)) continue;
    updates[`chatMembers/${chatId}/${uid}`] = null;
    updates[`typing/${chatId}/${uid}`] = null;
  }
  return updates;
}

/**
 * Refleja los miembros de cada chat en Realtime Database. Las reglas de RTDB
 * no pueden leer Firestore, así que `typing/{chatId}` se protege con esta
 * copia: solo los miembros leen y escriben "escribiendo…". Se llama desde
 * `onChatWritten`; `after` es `undefined` si el chat se borró.
 */
export async function syncMembers(chatId: string, before: string[] | undefined, after: string[] | undefined) {
  if (after === undefined) {
    await rtdb().ref().update({ [`chatMembers/${chatId}`]: null, [`typing/${chatId}`]: null });
    return;
  }
  const updates = memberUpdates(chatId, before ?? [], after);
  if (Object.keys(updates).length > 0) await rtdb().ref().update(updates);
}
