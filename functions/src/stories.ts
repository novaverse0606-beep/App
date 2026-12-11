import { Timestamp } from 'firebase-admin/firestore';
import { onDocumentDeleted } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { logger } from 'firebase-functions/v2';

import { db, storage } from './admin';

/**
 * Historia borrada (por su autor, por caducidad o por la política TTL):
 * elimina la foto de Storage y las visualizaciones.
 */
export const onStoryDeleted = onDocumentDeleted('stories/{storyId}', async (event) => {
  const story = event.data?.data();
  const path = story?.mediaPath as string | undefined;
  const author = story?.authorId as string | undefined;
  if (path && author && path.startsWith(`stories/${author}/`)) {
    try {
      await storage().bucket().file(path).delete({ ignoreNotFound: true });
    } catch (e) {
      logger.warn('No se pudo borrar la foto de la historia', { path, error: String(e) });
    }
  }
  await db().recursiveDelete(db().collection(`stories/${event.params.storyId}/viewers`));
});

/** Borra hasta [limit] historias caducadas. Devuelve cuántas borró. */
export async function deleteExpiredStories(now = Timestamp.now(), limit = 400): Promise<number> {
  const snap = await db().collection('stories').where('expiresAt', '<=', now).limit(limit).get();
  if (snap.empty) return 0;
  const batch = db().batch();
  snap.docs.forEach((d) => batch.delete(d.ref));
  await batch.commit();
  return snap.size;
}

/**
 * Limpieza horaria de historias caducadas. La app ya las oculta al pasar
 * 24 h; esto libera espacio aunque no se haya configurado la política TTL.
 */
export const cleanupExpiredStories = onSchedule('every 60 minutes', async () => {
  let total = 0;
  for (let i = 0; i < 10; i++) {
    const n = await deleteExpiredStories();
    total += n;
    if (n === 0) break;
  }
  if (total) logger.info('Historias caducadas eliminadas', { total });
});
