import { Timestamp } from 'firebase-admin/firestore';
import { onValueWritten } from 'firebase-functions/v2/database';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';

import { db } from './admin';

interface Status {
  state?: string;
  lastChanged?: number;
}

/** Último estado en bruto (privado del usuario) para recalcular sin RTDB. */
const rawRef = (uid: string) => db().doc(`users/${uid}/private/presence`);

/**
 * Calcula el documento público `presence/{uid}` aplicando la privacidad:
 * con "nadie" no se publica ni "en línea" ni la última conexión.
 */
export async function publishPresence(uid: string, status: Status | null): Promise<void> {
  const ref = db().doc(`presence/${uid}`);
  if (!status) {
    await ref.delete();
    return;
  }
  const settings = await db().doc(`users/${uid}/private/settings`).get();
  const hidden = settings.get('privacy.lastSeen') === 'nobody';
  await ref.set({
    online: !hidden && status.state === 'online',
    lastSeen: hidden || typeof status.lastChanged !== 'number'
      ? null
      : Timestamp.fromMillis(status.lastChanged),
  });
}

/** Refleja `status/{uid}` (Realtime Database) en Firestore. */
export const mirrorPresence = onValueWritten('/status/{uid}', async (event) => {
  const uid = event.params.uid;
  const status = event.data.after.val() as Status | null;
  if (status) {
    await rawRef(uid).set({ state: status.state ?? 'offline', lastChanged: status.lastChanged ?? null });
  } else {
    await rawRef(uid).delete();
  }
  await publishPresence(uid, status);
});

/** Al cambiar la privacidad, recalcula la presencia publicada. */
export const onPrivacyChanged = onDocumentWritten('users/{uid}/private/settings', async (event) => {
  const before = event.data?.before.get('privacy.lastSeen');
  const after = event.data?.after.get('privacy.lastSeen');
  if (before === after) return;
  const raw = await rawRef(event.params.uid).get();
  await publishPresence(event.params.uid, raw.exists ? (raw.data() as Status) : null);
});
