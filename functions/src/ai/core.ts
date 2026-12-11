import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions';
import { HttpsError, onCall, type CallableRequest } from 'firebase-functions/v2/https';

import { db, storage } from '../admin';
import { AiUnavailableError, aiProviders, anthropicKey, type ChatTurn } from './providers';

/**
 * AI_CORE en el servidor. Toda llamada vuelve a comprobar el consentimiento
 * guardado en `users/{uid}/private/ai`: el cliente no puede saltárselo.
 * Memoria aislada por usuario en `aiMemory/{uid}/entries`; no se entrena
 * ningún modelo: los recuerdos se recuperan por similitud (RAG).
 */

export const MAX_MEMORIES = 1000;
const MAX_QUESTION = 2000;
const MAX_HISTORY = 12;
const LEARN_BATCH = 200;
const MIN_SCORE = 0.35;

/** Peticiones diarias por usuario (contra abusos y costes). */
export const DAILY_LIMITS = { ask: 60, learn: 30, remember: 100, transcribe: 40 } as const;
type LimitKey = keyof typeof DAILY_LIMITS;

export interface AiSettings {
  enabled: boolean;
  learningEnabled: boolean;
  transcriptionEnabled: boolean;
  authorizedChatIds: string[];
  includeOthersMessages: boolean;
}

export function settingsFrom(raw: FirebaseFirestore.DocumentData | undefined): AiSettings {
  const b = (k: string) => raw?.[k] === true;
  return {
    enabled: b('enabled'),
    learningEnabled: b('learningEnabled'),
    transcriptionEnabled: b('transcriptionEnabled'),
    includeOthersMessages: b('includeOthersMessages'),
    authorizedChatIds: Array.isArray(raw?.authorizedChatIds) ? raw.authorizedChatIds.filter((x: unknown) => typeof x === 'string') : [],
  };
}

export function cosine(a: number[], b: number[]): number {
  let dot = 0, na = 0, nb = 0;
  for (let i = 0; i < Math.min(a.length, b.length); i++) {
    dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i];
  }
  return na && nb ? dot / Math.sqrt(na * nb) : 0;
}

interface MessageDoc {
  senderId?: string;
  type?: string;
  text?: string | null;
  enc?: string;
  deletedForAll?: boolean;
  deletedFor?: string[];
  transcript?: { status?: string; text?: string } | null;
  createdAt?: Timestamp;
}

/** Misma puerta que `LearningPolicy` en Dart (menos lo que ya filtró la consulta). */
export function learnableText(m: MessageDoc, uid: string, settings: AiSettings): string | null {
  if (!m.senderId || m.type === 'system') return null;
  if (m.senderId !== uid && !settings.includeOthersMessages) return null;
  if (m.deletedForAll || (m.deletedFor ?? []).includes(uid)) return null;
  // Con cifrado de extremo a extremo el servidor no ve el contenido.
  if (m.enc && m.enc !== 'none') return null;
  const text = m.type === 'voice' ? (m.transcript?.status === 'done' ? m.transcript.text : null)
    : m.type === 'text' ? m.text : null;
  const clean = (text ?? '').replace(/\s+/g, ' ').trim();
  return clean.length >= 3 ? clean.slice(0, 1000) : null;
}

function requireUid(request: CallableRequest): string {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Inicia sesión.');
  return uid;
}

async function loadSettings(uid: string): Promise<AiSettings> {
  return settingsFrom((await db().doc(`users/${uid}/private/ai`).get()).data());
}

async function requireEnabled(uid: string): Promise<AiSettings> {
  const settings = await loadSettings(uid);
  if (!settings.enabled) throw new HttpsError('failed-precondition', 'Activa el asistente en Ajustes → Asistente IA.');
  return settings;
}

/** Cuenta una petición del día; falla si se superó el límite. */
async function consume(uid: string, key: LimitKey) {
  const day = new Date().toISOString().slice(0, 10);
  const ref = db().doc(`aiUsage/${uid}`);
  await db().runTransaction(async (tx) => {
    const doc = await tx.get(ref);
    const sameDay = doc.get('day') === day;
    const used = sameDay ? Number(doc.get(key) ?? 0) : 0;
    if (used >= DAILY_LIMITS[key]) {
      throw new HttpsError('resource-exhausted', 'Alcanzaste el límite diario del asistente. Vuelve a intentarlo mañana.');
    }
    tx.set(ref, sameDay ? { [key]: used + 1 } : { day, [key]: 1 }, { merge: sameDay });
  });
}

function mapError(e: unknown): never {
  if (e instanceof HttpsError) throw e;
  if (e instanceof AiUnavailableError) throw new HttpsError('unavailable', e.message);
  logger.error('AI_CORE', { error: String(e) });
  throw new HttpsError('internal', 'El asistente no está disponible ahora.');
}

const memories = (uid: string) => db().collection(`aiMemory/${uid}/entries`);

async function storeMemories(uid: string, items: { text: string; kind: string }[], source: { chatId: string; messageIds: string[] } | null) {
  if (items.length === 0) return 0;
  const count = (await memories(uid).count().get()).data().count;
  const room = Math.max(0, MAX_MEMORIES - count);
  const accepted = items.slice(0, room);
  if (accepted.length === 0) throw new HttpsError('resource-exhausted', `Tienes ${MAX_MEMORIES} recuerdos: borra algunos para añadir más.`);
  const vectors = await aiProviders().embedder.embed(accepted.map((i) => i.text), 'document');
  const batch = db().batch();
  accepted.forEach((item, i) => {
    batch.set(memories(uid).doc(), {
      text: item.text.slice(0, 2000),
      kind: item.kind,
      embedding: vectors[i],
      source,
      createdAt: FieldValue.serverTimestamp(),
      lastUsedAt: null,
    });
  });
  await batch.commit();
  return accepted.length;
}

const callOptions = { secrets: [anthropicKey], timeoutSeconds: 120, memory: '512MiB' as const };

/** Pregunta al asistente. Recupera los recuerdos más parecidos y responde. */
export const aiAsk = onCall(callOptions, async (request) => {
  const uid = requireUid(request);
  const data = (request.data ?? {}) as { question?: unknown; history?: unknown };
  const question = typeof data.question === 'string' ? data.question.trim() : '';
  if (!question || question.length > MAX_QUESTION) throw new HttpsError('invalid-argument', 'Pregunta vacía o demasiado larga.');
  const history: ChatTurn[] = (Array.isArray(data.history) ? data.history : [])
    .filter((t): t is ChatTurn => !!t && (t.role === 'user' || t.role === 'assistant') && typeof t.content === 'string')
    .slice(-MAX_HISTORY)
    .map((t) => ({ role: t.role, content: t.content.slice(0, 4000) }));
  try {
    await requireEnabled(uid);
    await consume(uid, 'ask');
    const { llm, embedder } = aiProviders();
    const [query] = await embedder.embed([question], 'query');
    const all = await memories(uid).limit(MAX_MEMORIES).get();
    const ranked = all.docs
      .map((d) => ({ doc: d, score: cosine(query, (d.get('embedding') as number[] | undefined) ?? []) }))
      .filter((r) => r.score >= MIN_SCORE)
      .sort((a, b) => b.score - a.score)
      .slice(0, 6);
    const answer = await llm.answer(question, ranked.map((r) => r.doc.get('text') as string), history);
    if (ranked.length) {
      const batch = db().batch();
      for (const r of ranked) batch.update(r.doc.ref, { lastUsedAt: FieldValue.serverTimestamp() });
      await batch.commit();
    }
    return { answer, memoryIds: ranked.map((r) => r.doc.id) };
  } catch (e) {
    mapError(e);
  }
});

/** Guarda un recuerdo escrito por el propio usuario. */
export const aiRemember = onCall(callOptions, async (request) => {
  const uid = requireUid(request);
  const text = typeof request.data?.text === 'string' ? request.data.text.trim() : '';
  if (text.length < 3 || text.length > 500) throw new HttpsError('invalid-argument', 'El recuerdo debe tener entre 3 y 500 caracteres.');
  try {
    await requireEnabled(uid);
    await consume(uid, 'remember');
    return { added: await storeMemories(uid, [{ text, kind: 'fact' }], null) };
  } catch (e) {
    mapError(e);
  }
});

/**
 * Aprende de los mensajes nuevos de un chat autorizado. Solo los mensajes
 * propios salvo que el usuario incluya los de los demás. Avanza un cursor
 * (`aiState/{uid}`, solo servidor) para no procesar nada dos veces.
 */
export const aiLearn = onCall(callOptions, async (request) => {
  const uid = requireUid(request);
  const chatId = typeof request.data?.chatId === 'string' ? request.data.chatId : '';
  if (!chatId) throw new HttpsError('invalid-argument', 'Falta el chat.');
  try {
    const settings = await requireEnabled(uid);
    if (!settings.learningEnabled) throw new HttpsError('failed-precondition', 'El aprendizaje está desactivado.');
    if (!settings.authorizedChatIds.includes(chatId)) throw new HttpsError('permission-denied', 'No autorizaste este chat.');
    const chat = await db().doc(`chats/${chatId}`).get();
    if (!((chat.get('members') as string[] | undefined) ?? []).includes(uid)) {
      throw new HttpsError('permission-denied', 'No participas en este chat.');
    }
    await consume(uid, 'learn');

    const stateRef = db().doc(`aiState/${uid}`);
    const cursor = (await stateRef.get()).get(`cursors.${chatId}`) as Timestamp | undefined;
    let query = db().collection(`chats/${chatId}/messages`).orderBy('createdAt', 'desc').limit(LEARN_BATCH);
    if (cursor) query = query.where('createdAt', '>', cursor);
    const docs = (await query.get()).docs.reverse();
    if (docs.length === 0) return { added: 0, processed: 0 };

    const picked = docs
      .map((d) => ({ id: d.id, text: learnableText(d.data() as MessageDoc, uid, settings) }))
      .filter((m): m is { id: string; text: string } => m.text !== null);
    let added = 0;
    if (picked.length) {
      const known = (await memories(uid).orderBy('createdAt', 'desc').limit(60).get()).docs.map((d) => d.get('text') as string);
      const extracted = (await aiProviders().llm.extractMemories(picked.map((p) => p.text), known))
        .filter((m) => typeof m.text === 'string' && m.text.trim().length >= 3)
        .slice(0, 20);
      added = await storeMemories(uid, extracted, { chatId, messageIds: picked.slice(-50).map((p) => p.id) });
    }
    const last = docs[docs.length - 1].get('createdAt') as Timestamp | undefined;
    if (last) await stateRef.set({ cursors: { [chatId]: last } }, { merge: true });
    return { added, processed: picked.length };
  } catch (e) {
    mapError(e);
  }
});

/**
 * Transcribe una nota de voz. La pide un miembro que activó la
 * transcripción; el texto queda en el mensaje (`transcript`) para todos
 * los miembros, que ya tenían acceso al audio.
 */
export const transcribeVoice = onCall({ ...callOptions, timeoutSeconds: 540 }, async (request) => {
  const uid = requireUid(request);
  const { chatId, messageId } = (request.data ?? {}) as { chatId?: unknown; messageId?: unknown };
  if (typeof chatId !== 'string' || typeof messageId !== 'string') throw new HttpsError('invalid-argument', 'Faltan datos.');
  const ref = db().doc(`chats/${chatId}/messages/${messageId}`);
  try {
    const settings = await requireEnabled(uid);
    if (!settings.transcriptionEnabled) throw new HttpsError('failed-precondition', 'Activa la transcripción en Ajustes → Asistente IA.');
    const chat = await db().doc(`chats/${chatId}`).get();
    if (!((chat.get('members') as string[] | undefined) ?? []).includes(uid)) {
      throw new HttpsError('permission-denied', 'No participas en este chat.');
    }
    const message = await ref.get();
    const path = message.get('attachment.storagePath') as string | undefined;
    if (!message.exists || message.get('type') !== 'voice' || message.get('deletedForAll') === true || !path) {
      throw new HttpsError('not-found', 'Nota de voz no encontrada.');
    }
    if (message.get('enc') && message.get('enc') !== 'none') {
      throw new HttpsError('failed-precondition', 'Las notas cifradas solo se pueden transcribir en el dispositivo.');
    }
    const existing = message.get('transcript.status') as string | undefined;
    if (existing === 'done') return { status: 'done', text: message.get('transcript.text') as string };
    await consume(uid, 'transcribe');
    await ref.update({ transcript: { status: 'pending' } });
    try {
      const bucket = storage().bucket().name;
      const result = await aiProviders().transcriber.transcribe(`gs://${bucket}/${path}`);
      const text = result.text.slice(0, 20000);
      await ref.update({ transcript: { status: text ? 'done' : 'failed', text: text || null, lang: result.language ?? null } });
      return { status: text ? 'done' : 'failed', text };
    } catch (e) {
      await ref.update({ transcript: { status: 'failed' } });
      throw e;
    }
  } catch (e) {
    mapError(e);
  }
});
