import { FieldValue } from 'firebase-admin/firestore';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';

import { db } from './admin';
import { syncMembers } from './chat_members';
import { notifyAddedToGroup } from './notifications';

/** Mismas acciones que `SystemAction` en Dart. */
export type SystemAction =
  | 'created' | 'added' | 'removed' | 'left' | 'joined' | 'renamed'
  | 'photoChanged' | 'descriptionChanged' | 'promoted' | 'demoted';

export interface SystemEvent {
  action: SystemAction;
  actor: string;
  targets: string[];
  title?: string;
}

interface ChatData {
  type?: string;
  members?: string[];
  admins?: string[];
  title?: string | null;
  photoUrl?: string | null;
  description?: string | null;
  updatedBy?: string;
  createdBy?: string;
  createdAt?: FirebaseFirestore.Timestamp;
}

const minus = (a: string[], b: string[]) => a.filter((x) => !b.includes(x));

/**
 * Eventos de sistema que produce un cambio de grupo o canal. En canales
 * no se registran altas, bajas ni administradores (serían ruido para
 * miles de suscriptores).
 */
export function diffChat(before: ChatData, after: ChatData, now = Date.now()): SystemEvent[] {
  const actor = after.updatedBy;
  if (!actor || after.type === 'direct') return [];
  const channel = after.type === 'channel';
  const events: SystemEvent[] = [];
  const bMembers = before.members ?? [];
  const aMembers = after.members ?? [];

  if (!channel) {
    const added = minus(aMembers, bMembers);
    const removed = minus(bMembers, aMembers);
    if (added.includes(actor)) events.push({ action: 'joined', actor, targets: [] });
    const others = added.filter((u) => u !== actor);
    if (others.length) events.push({ action: 'added', actor, targets: others });
    if (removed.includes(actor)) events.push({ action: 'left', actor, targets: [] });
    const kicked = removed.filter((u) => u !== actor);
    if (kicked.length) events.push({ action: 'removed', actor, targets: kicked });

    const bAdmins = before.admins ?? [];
    const aAdmins = after.admins ?? [];
    const promoted = minus(aAdmins, bAdmins);
    // Quien deja de ser administrador por salir o ser expulsado no cuenta.
    const demoted = minus(bAdmins, aAdmins).filter((u) => aMembers.includes(u));
    if (promoted.length) events.push({ action: 'promoted', actor, targets: promoted });
    if (demoted.length) events.push({ action: 'demoted', actor, targets: demoted });
  }

  if ((after.title ?? null) !== (before.title ?? null) && after.title) {
    events.push({ action: 'renamed', actor, targets: [], title: after.title });
  }
  // La foto inicial se sube justo después de crear el grupo: no se avisa.
  const created = after.createdAt?.toMillis() ?? 0;
  const initialPhoto = !before.photoUrl && now - created < 2 * 60 * 1000;
  if ((after.photoUrl ?? null) !== (before.photoUrl ?? null) && !initialPhoto) {
    events.push({ action: 'photoChanged', actor, targets: [] });
  }
  if ((after.description ?? null) !== (before.description ?? null)) {
    events.push({ action: 'descriptionChanged', actor, targets: [] });
  }
  return events;
}

/** Texto del aviso (misma redacción que `describeSystemEvent` en Dart). */
export function describe(e: SystemEvent, name: (uid: string) => string, channel: boolean): string {
  const list = e.targets.map(name);
  const targets = list.length <= 1 ? (list[0] ?? '') : `${list.slice(0, -1).join(', ')} y ${list[list.length - 1]}`;
  const actor = name(e.actor);
  const kind = channel ? 'el canal' : 'el grupo';
  switch (e.action) {
    case 'created': return `${actor} creó ${kind}${e.title ? ` «${e.title}»` : ''}`;
    case 'added': return `${actor} añadió a ${targets}`;
    case 'removed': return `${actor} eliminó a ${targets}`;
    case 'left': return `${actor} salió`;
    case 'joined': return `${actor} se unió`;
    case 'renamed': return `${actor} cambió el nombre a «${e.title ?? ''}»`;
    case 'photoChanged': return `${actor} cambió la foto`;
    case 'descriptionChanged': return `${actor} cambió la descripción`;
    case 'promoted': return `${actor} nombró administrador${e.targets.length > 1 ? 'es' : ''} a ${targets}`;
    case 'demoted': return `${actor} quitó como administrador a ${targets}`;
  }
}

/** Escribe los avisos como mensajes `system` y actualiza el último mensaje. */
async function writeEvents(chatId: string, channel: boolean, events: SystemEvent[]) {
  if (events.length === 0) return;
  const uids = [...new Set(events.flatMap((e) => [e.actor, ...e.targets]))];
  const users = await db().getAll(...uids.map((u) => db().doc(`users/${u}`)));
  const names = new Map(users.map((u) => [u.id, (u.get('displayName') as string | undefined) ?? 'Alguien']));
  const name = (uid: string) => names.get(uid) ?? 'Alguien';

  const chatRef = db().doc(`chats/${chatId}`);
  const batch = db().batch();
  let last: { id: string; event: SystemEvent } | undefined;
  for (const event of events) {
    const ref = chatRef.collection('messages').doc();
    batch.set(ref, {
      senderId: event.actor,
      type: 'system',
      text: null,
      enc: 'none',
      system: { action: event.action, targets: event.targets, ...(event.title ? { title: event.title } : {}) },
      reactions: {},
      keywords: [],
      deletedForAll: false,
      deletedFor: [],
      createdAt: FieldValue.serverTimestamp(),
    });
    last = { id: ref.id, event };
  }
  if (last) {
    const { id, event } = last;
    batch.update(chatRef, {
      lastMessage: {
        id,
        senderId: event.actor,
        type: 'system',
        preview: describe(event, name, channel).slice(0, 120),
        createdAt: FieldValue.serverTimestamp(),
        system: { action: event.action, targets: event.targets, ...(event.title ? { title: event.title } : {}) },
      },
      lastMessageAt: FieldValue.serverTimestamp(),
    });
  }
  await batch.commit();
}

/** Grupo o canal nuevo: aviso "X creó el grupo". */
async function chatCreated(chatId: string, chat: ChatData) {
  if (chat.type === 'direct' || !chat.createdBy) return;
  await writeEvents(chatId, chat.type === 'channel', [
    { action: 'created', actor: chat.createdBy, targets: [], title: chat.title ?? undefined },
  ]);
  if (chat.type === 'group') {
    await notifyAddedToGroup(chatId, chat.title, chat.createdBy, chat.members ?? []);
  }
}

/** Cambios de miembros, administradores, nombre, foto o descripción. */
async function chatUpdated(chatId: string, before: ChatData, after: ChatData) {
  await writeEvents(chatId, after.type === 'channel', diffChat(before, after));
  // En los canales cada uno se une solo: no hay a quién avisar.
  if (after.type === 'group' && after.updatedBy) {
    const added = (after.members ?? []).filter((u) => !(before.members ?? []).includes(u));
    await notifyAddedToGroup(chatId, after.title, after.updatedBy, added);
  }
}

/**
 * Un único disparador por escritura del chat (cada mensaje lo actualiza dos
 * veces: último mensaje y no leídos), en vez de tres funciones distintas.
 * Sale enseguida si no cambió nada que le interese.
 */
export const onChatWritten = onDocumentWritten('chats/{chatId}', async (event) => {
  const { chatId } = event.params;
  const before = event.data?.before.exists ? (event.data.before.data() as ChatData) : undefined;
  const after = event.data?.after.exists ? (event.data.after.data() as ChatData) : undefined;
  await syncMembers(chatId, before?.members, after?.members);
  if (!before && after) await chatCreated(chatId, after);
  else if (before && after) await chatUpdated(chatId, before, after);
});
