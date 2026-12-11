import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { getMessaging, type FidMessage, type TopicMessage } from 'firebase-admin/messaging';
import { logger } from 'firebase-functions/v2';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';

import { db } from './admin';

/** Mismas claves que `NotificationSettings` en Dart. */
export interface NotificationPrefs {
  messages: boolean;
  groups: boolean;
  activity: boolean;
  preview: boolean;
}

export const defaultPrefs: NotificationPrefs = { messages: true, groups: true, activity: true, preview: true };

/** Qué preferencia controla cada push. */
export type PushKind = 'messages' | 'groups' | 'activity';

export interface Push {
  kind: PushKind;
  title: string;
  /** Texto con vista previa del contenido. */
  body: string;
  /** Texto sin contenido (vista previa desactivada o cifrado). */
  privateBody: string;
  /** Chat al que pertenece: se respeta si el destinatario lo silenció. */
  chatId?: string;
  /** Agrupa en el sistema: una notificación por chat o por elemento. */
  tag: string;
  data: Record<string, string>;
}

/** Errores de FCM que significan que el destino ya no existe. */
const deadTargetErrors = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

const userChunk = 100;
const fcmChunk = 500;

export function prefsFrom(raw: unknown): NotificationPrefs {
  const m = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  const flag = (k: keyof NotificationPrefs) => (typeof m[k] === 'boolean' ? (m[k] as boolean) : defaultPrefs[k]);
  return { messages: flag('messages'), groups: flag('groups'), activity: flag('activity'), preview: flag('preview') };
}

/** Igual que `ChatSettings.isMutedAt` en Dart. */
export function isMuted(settings: { muted?: boolean; mutedUntil?: Timestamp | null } | undefined, now = Date.now()) {
  if (!settings?.muted) return false;
  const until = settings.mutedUntil;
  return !until || until.toMillis() > now;
}

const inEmulator = () => process.env.FUNCTIONS_EMULATOR === 'true';

interface Target { uid: string; deviceRef: FirebaseFirestore.DocumentReference; fid: string; body: string }

/** Dispositivos de [uid] que deben recibir [push], o ninguno. */
async function targetsFor(uid: string, push: Push): Promise<Target[]> {
  const userRef = db().doc(`users/${uid}`);
  const [settings, chatSettings, devices] = await Promise.all([
    userRef.collection('private').doc('settings').get(),
    push.chatId ? userRef.collection('chatSettings').doc(push.chatId).get() : Promise.resolve(undefined),
    userRef.collection('devices').get(),
  ]);
  const prefs = prefsFrom(settings.get('notifications'));
  if (!prefs[push.kind]) return [];
  if (chatSettings?.exists && isMuted(chatSettings.data())) return [];
  const body = prefs.preview && push.body ? push.body : push.privateBody;
  return devices.docs
    .map((d) => ({ uid, deviceRef: d.ref, fid: d.get('fid') as unknown, body }))
    .filter((t): t is Target => typeof t.fid === 'string' && t.fid.length > 0);
}

function toMessage(t: Target, push: Push): FidMessage {
  return {
    fid: t.fid,
    notification: { title: push.title, body: t.body },
    data: push.data,
    android: {
      priority: 'high',
      notification: { channelId: 'messages', tag: push.tag, color: '#B7FF00' },
    },
    apns: { payload: { aps: { sound: 'default', threadId: push.tag } } },
  };
}

/**
 * Envía [push] a todos los dispositivos de [uids], respetando sus
 * preferencias y los chats silenciados. Borra los dispositivos cuyo FID
 * ya no es válido. En el emulador no llama a FCM: deja cada envío en
 * `_emulatorPush` para poder comprobarlo en las pruebas.
 */
export async function sendPush(uids: string[], push: Push): Promise<number> {
  const targets: Target[] = [];
  const unique = [...new Set(uids)];
  for (let i = 0; i < unique.length; i += userChunk) {
    const batch = await Promise.all(unique.slice(i, i + userChunk).map((u) => targetsFor(u, push)));
    targets.push(...batch.flat());
  }
  if (targets.length === 0) return 0;

  if (inEmulator()) {
    const writer = db().batch();
    for (const t of targets) {
      writer.set(db().collection('_emulatorPush').doc(), {
        uid: t.uid, fid: t.fid, title: push.title, body: t.body, data: push.data, tag: push.tag,
        createdAt: FieldValue.serverTimestamp(),
      });
    }
    await writer.commit();
    return targets.length;
  }

  let sent = 0;
  for (let i = 0; i < targets.length; i += fcmChunk) {
    const chunk = targets.slice(i, i + fcmChunk);
    const res = await getMessaging().sendEach(chunk.map((t) => toMessage(t, push)));
    sent += res.successCount;
    const dead = res.responses
      .map((r, j) => (!r.success && r.error && deadTargetErrors.has(r.error.code) ? chunk[j] : null))
      .filter((t): t is Target => t !== null);
    if (dead.length) {
      await Promise.all(dead.map((t) => t.deviceRef.delete().catch(() => undefined)));
      logger.info('Dispositivos sin registro eliminados', { count: dead.length });
    }
  }
  return sent;
}

/**
 * Temas de FCM de un canal público. Cada dispositivo se suscribe a uno solo
 * según su ajuste de vista previa (ver `ChannelTopicSync` en Dart), y a
 * ninguno si desactivó los avisos de grupos o silenció el canal.
 */
export function channelTopics(chatId: string) {
  return { preview: `ch_${chatId}_p`, private: `ch_${chatId}_n` };
}

/**
 * Push de un canal público por temas: dos envíos por publicación en vez de
 * leer los ajustes y dispositivos de miles de suscriptores. Solo para
 * canales públicos: suscribirse a un tema no exige permisos, así que nunca
 * se usa para contenido privado.
 */
export async function sendChannelPush(chatId: string, push: Push): Promise<void> {
  const topics = channelTopics(chatId);
  const variants = [
    { topic: topics.preview, body: push.body || push.privateBody },
    { topic: topics.private, body: push.privateBody },
  ];
  if (inEmulator()) {
    const writer = db().batch();
    for (const v of variants) {
      writer.set(db().collection('_emulatorPush').doc(), {
        topic: v.topic, title: push.title, body: v.body, data: push.data, tag: push.tag,
        createdAt: FieldValue.serverTimestamp(),
      });
    }
    await writer.commit();
    return;
  }
  const messages: TopicMessage[] = variants.map((v) => ({
    topic: v.topic,
    notification: { title: push.title, body: v.body },
    data: push.data,
    android: { priority: 'high', notification: { channelId: 'messages', tag: push.tag, color: '#B7FF00' } },
    apns: { payload: { aps: { sound: 'default', threadId: push.tag } } },
  }));
  const res = await getMessaging().sendEach(messages);
  if (res.failureCount > 0) {
    logger.warn('Fallo al enviar push de canal', {
      chatId, errors: res.responses.filter((r) => !r.success).map((r) => r.error?.code),
    });
  }
}

export type ActivityType = 'reaction' | 'story_reply' | 'group_added' | 'contact_added';

export interface ActivityItem {
  type: ActivityType;
  actorId: string;
  chatId?: string;
  messageId?: string;
  storyId?: string;
  emoji?: string;
  preview?: string;
  title?: string;
}

/** Crea (o renueva) un elemento de la pestaña Actividad de [uid]. */
export async function addActivity(uid: string, id: string, item: ActivityItem) {
  const clean = Object.fromEntries(Object.entries(item).filter(([, v]) => v !== undefined && v !== ''));
  await db().doc(`notifications/${uid}/items/${id}`).set({
    ...clean,
    read: false,
    createdAt: FieldValue.serverTimestamp(),
  });
}

export async function removeActivity(uid: string, id: string) {
  await db().doc(`notifications/${uid}/items/${id}`).delete();
}

export async function displayName(uid: string): Promise<string> {
  const user = await db().doc(`users/${uid}`).get();
  return (user.get('displayName') as string | undefined) ?? 'Alguien';
}

/** "X te agregó a sus contactos". */
export const onContactAdded = onDocumentCreated('users/{uid}/contacts/{contactId}', async (event) => {
  const { uid, contactId } = event.params;
  if (uid === contactId) return;
  const contact = await db().doc(`users/${contactId}`).get();
  if (!contact.exists) return;
  await addActivity(contactId, `contact_added_${uid}`, { type: 'contact_added', actorId: uid });
  const name = await displayName(uid);
  const text = `${name} te agregó a sus contactos`;
  await sendPush([contactId], {
    kind: 'activity', title: 'Zync', body: text, privateBody: text, tag: `contact_${uid}`,
    data: { type: 'contact_added', actorId: uid },
  });
});

/** "X te añadió al grupo «T»" para cada miembro nuevo que no sea quien añade. */
export async function notifyAddedToGroup(chatId: string, title: string | null | undefined, actor: string, added: string[]) {
  const targets = added.filter((u) => u !== actor);
  if (targets.length === 0) return;
  await Promise.all(targets.map((u) => addActivity(u, `group_added_${chatId}`, {
    type: 'group_added', actorId: actor, chatId, title: title ?? undefined,
  })));
  const name = await displayName(actor);
  const text = title ? `${name} te añadió a «${title}»` : `${name} te añadió a un grupo`;
  await sendPush(targets, {
    kind: 'activity', title: title || 'Zync', body: text, privateBody: text, chatId, tag: `group_${chatId}`,
    data: { type: 'group_added', chatId, actorId: actor },
  });
}
