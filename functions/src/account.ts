import { FieldValue } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions';
import { HttpsError, onCall } from 'firebase-functions/v2/https';

import { auth, db, rtdb, storage } from './admin';

/** Máxima antigüedad del inicio de sesión para borrar la cuenta. */
const RECENT_LOGIN_SECONDS = 5 * 60;

/**
 * Elimina la cuenta del usuario autenticado y sus datos personales.
 *
 * - Perfil, reserva de username, ajustes, contactos, favoritos, dispositivos.
 * - Presencia, actividad, memoria de IA, historias y sus archivos.
 * - Sale de grupos y canales (si era el único admin, se promueve a otro).
 * - Los mensajes enviados en chats ajenos se conservan para los demás.
 *
 * Exige un inicio de sesión reciente (el cliente reautentica antes).
 */
export const deleteAccount = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Inicia sesión.');
  const authTime = Number(request.auth?.token.auth_time ?? 0);
  if (Date.now() / 1000 - authTime > RECENT_LOGIN_SECONDS) {
    throw new HttpsError('permission-denied', 'Se requiere un inicio de sesión reciente.');
  }

  await deleteUserData(uid);
  await auth().deleteUser(uid);
  logger.info('Cuenta eliminada', { uid });
  return { ok: true };
});

export async function deleteUserData(uid: string): Promise<void> {
  const firestore = db();
  const userRef = firestore.doc(`users/${uid}`);
  const user = await userRef.get();
  const username = user.get('username') as string | undefined;

  // 1. Grupos y canales: salir. Los chats directos se conservan para el otro.
  const chats = await firestore.collection('chats').where('members', 'array-contains', uid).get();
  for (const chat of chats.docs) {
    if (chat.get('type') === 'direct') continue;
    const members = (chat.get('members') as string[]).filter((m) => m !== uid);
    if (members.length === 0) {
      await firestore.recursiveDelete(chat.ref);
      continue;
    }
    let admins = ((chat.get('admins') as string[]) ?? []).filter((a) => a !== uid);
    if (admins.length === 0) admins = [members[0]];
    await chat.ref.update({
      members,
      admins,
      [`memberState.${uid}`]: FieldValue.delete(),
      [`typing.${uid}`]: FieldValue.delete(),
      [`unread.${uid}`]: FieldValue.delete(),
    });
  }

  // 2. Historias propias (con sus visualizaciones).
  const stories = await firestore.collection('stories').where('authorId', '==', uid).get();
  await Promise.all(stories.docs.map((s) => firestore.recursiveDelete(s.ref)));

  // 3. Documentos personales.
  await Promise.all([
    firestore.recursiveDelete(userRef),
    firestore.recursiveDelete(firestore.doc(`notifications/${uid}`)),
    firestore.recursiveDelete(firestore.doc(`aiMemory/${uid}`)),
    firestore.doc(`aiState/${uid}`).delete(),
    firestore.doc(`aiUsage/${uid}`).delete(),
    firestore.doc(`presence/${uid}`).delete(),
    username ? firestore.doc(`usernames/${username}`).delete() : Promise.resolve(),
  ]);

  // 4. Archivos y presencia en tiempo real.
  const bucket = storage().bucket();
  await Promise.all([
    bucket.deleteFiles({ prefix: `users/${uid}/` }),
    bucket.deleteFiles({ prefix: `stories/${uid}/` }),
    rtdb().ref(`status/${uid}`).remove(),
  ]);
}
