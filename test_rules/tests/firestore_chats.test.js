import { describe, it, before, after, beforeEach } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, writeBatch, serverTimestamp,
  collection, query, where, arrayUnion, arrayRemove, deleteField, Timestamp,
} from 'firebase/firestore';
import { createEnv, seed } from './helpers.js';

let env;
const DIRECT = 'direct_ana_beto';
const newChat = (extra) => ({
  admins: [], title: null, photoUrl: null, description: null, createdBy: 'ana',
  createdAt: serverTimestamp(), lastMessage: null, lastMessageAt: serverTimestamp(),
  memberState: {}, typing: {}, unread: {}, pinnedMessageIds: [], ...extra,
});
const textMessage = (senderId, text = 'Hola') => ({
  senderId, type: 'text', text, enc: 'none', attachment: null, replyTo: null,
  forwardedFrom: null, reactions: {}, keywords: ['hola'], deletedForAll: false,
  deletedFor: [], createdAt: serverTimestamp(),
});
const db = (uid) => env.authenticatedContext(uid).firestore();

async function seedBase() {
  await seed(env, async (fs) => {
    for (const u of ['ana', 'beto', 'carla']) await setDoc(doc(fs, 'users', u), { username: u });
    await setDoc(doc(fs, 'chats', DIRECT), {
      ...newChat({ type: 'direct', members: ['ana', 'beto'] }),
      createdAt: Timestamp.now(), lastMessageAt: Timestamp.now(),
    });
    await setDoc(doc(fs, 'chats', 'grupo1'), {
      ...newChat({ type: 'group', members: ['ana', 'beto'], admins: ['ana'], title: 'Equipo' }),
      createdAt: Timestamp.now(), lastMessageAt: Timestamp.now(),
    });
    await setDoc(doc(fs, 'chats', 'canal1'), {
      ...newChat({ type: 'channel', members: ['ana', 'beto'], admins: ['ana'], title: 'Noticias' }),
      createdAt: Timestamp.now(), lastMessageAt: Timestamp.now(),
    });
    await setDoc(doc(fs, `chats/${DIRECT}/messages/m1`), { ...textMessage('beto'), createdAt: Timestamp.now() });
  });
}

describe('chats', () => {
  before(async () => { env = await createEnv(); });
  after(async () => { await env.cleanup(); });
  beforeEach(async () => { await env.clearFirestore(); await seedBase(); });

  it('crea chat directo con id determinista', async () => {
    await assertSucceeds(setDoc(doc(db('ana'), 'chats', 'direct_ana_carla'),
      newChat({ type: 'direct', members: ['ana', 'carla'] })));
  });

  it('rechaza chat directo con id incorrecto o sin ser miembro', async () => {
    await assertFails(setDoc(doc(db('ana'), 'chats', 'cualquiera'),
      newChat({ type: 'direct', members: ['ana', 'carla'] })));
    await assertFails(setDoc(doc(db('ana'), 'chats', 'direct_beto_carla'),
      newChat({ type: 'direct', members: ['beto', 'carla'] })));
    await assertFails(setDoc(doc(db('ana'), 'chats', 'direct_ana_nadie'),
      newChat({ type: 'direct', members: ['ana', 'nadie'] })));
  });

  it('crea grupo siendo el único administrador', async () => {
    await assertSucceeds(setDoc(doc(db('ana'), 'chats', 'g2'),
      newChat({ type: 'group', members: ['ana', 'beto', 'carla'], admins: ['ana'], title: 'Amigos' })));
    await assertFails(setDoc(doc(db('ana'), 'chats', 'g3'),
      newChat({ type: 'group', members: ['ana', 'beto'], admins: ['ana', 'beto'], title: 'X' })));
  });

  it('solo los miembros leen el chat y sus mensajes', async () => {
    await assertSucceeds(getDoc(doc(db('ana'), 'chats', DIRECT)));
    await assertFails(getDoc(doc(db('carla'), 'chats', DIRECT)));
    await assertFails(getDoc(doc(db('carla'), `chats/${DIRECT}/messages/m1`)));
    await assertSucceeds(getDoc(doc(db('carla'), 'chats', 'no_existe')));
  });

  it('lista solo chats propios', async () => {
    const d = db('ana');
    await assertSucceeds(getDocs(query(collection(d, 'chats'), where('members', 'array-contains', 'ana'))));
    await assertFails(getDocs(collection(d, 'chats')));
  });

  it('envía mensaje y actualiza el último mensaje', async () => {
    const d = db('ana');
    const b = writeBatch(d);
    b.set(doc(d, `chats/${DIRECT}/messages/m2`), textMessage('ana'));
    b.update(doc(d, 'chats', DIRECT), {
      lastMessage: { id: 'm2', senderId: 'ana', type: 'text', preview: 'Hola', createdAt: serverTimestamp() },
      lastMessageAt: serverTimestamp(),
    });
    await assertSucceeds(b.commit());
  });

  it('rechaza suplantación, no miembros y mensajes inválidos', async () => {
    await assertFails(setDoc(doc(db('ana'), `chats/${DIRECT}/messages/x1`), textMessage('beto')));
    await assertFails(setDoc(doc(db('carla'), `chats/${DIRECT}/messages/x2`), textMessage('carla')));
    await assertFails(setDoc(doc(db('ana'), `chats/${DIRECT}/messages/x3`), textMessage('ana', '')));
    await assertFails(setDoc(doc(db('ana'), `chats/${DIRECT}/messages/x4`), textMessage('ana', 'x'.repeat(4001))));
    await assertFails(setDoc(doc(db('ana'), `chats/${DIRECT}/messages/x5`),
      { ...textMessage('ana'), reactions: { beto: '👍' } }));
  });

  it('adjuntos deben estar en la carpeta del chat', async () => {
    const att = (path) => ({ ...textMessage('ana'), type: 'voice', text: null,
      attachment: { url: 'https://x', storagePath: path, mimeType: 'audio/mp4', sizeBytes: 1000 } });
    await assertSucceeds(setDoc(doc(db('ana'), `chats/${DIRECT}/messages/v1`), att(`chats/${DIRECT}/voice/a.m4a`)));
    await assertFails(setDoc(doc(db('ana'), `chats/${DIRECT}/messages/v2`), att('chats/otro/voice/a.m4a')));
  });

  it('en canales solo publican administradores', async () => {
    await assertSucceeds(setDoc(doc(db('ana'), 'chats/canal1/messages/c1'), textMessage('ana')));
    await assertFails(setDoc(doc(db('beto'), 'chats/canal1/messages/c2'), textMessage('beto')));
  });

  it('edita solo mensajes propios', async () => {
    const edit = { text: 'Editado', editedAt: serverTimestamp(), keywords: ['editado'] };
    await assertSucceeds(updateDoc(doc(db('beto'), `chats/${DIRECT}/messages/m1`), edit));
    await assertFails(updateDoc(doc(db('ana'), `chats/${DIRECT}/messages/m1`), edit));
  });

  it('eliminar para todos vacía el contenido', async () => {
    const ref = (u) => doc(db(u), `chats/${DIRECT}/messages/m1`);
    await assertFails(updateDoc(ref('ana'), { deletedForAll: true, text: null, keywords: [] }));
    await assertFails(updateDoc(ref('beto'), { deletedForAll: true }));
    await assertSucceeds(updateDoc(ref('beto'), { deletedForAll: true, text: null, keywords: [] }));
  });

  it('reacciones: solo la propia', async () => {
    const ref = doc(db('ana'), `chats/${DIRECT}/messages/m1`);
    await assertSucceeds(updateDoc(ref, { 'reactions.ana': '🔥' }));
    await assertFails(updateDoc(ref, { 'reactions.beto': '🔥' }));
  });

  it('eliminar para mí', async () => {
    const ref = doc(db('ana'), `chats/${DIRECT}/messages/m1`);
    await assertSucceeds(updateDoc(ref, { deletedFor: arrayUnion('ana') }));
    await assertFails(updateDoc(doc(db('ana'), `chats/${DIRECT}/messages/m1`), { deletedFor: ['ana', 'beto'] }));
  });

  it('estado de lectura: solo el propio y contador a cero', async () => {
    const ref = doc(db('ana'), 'chats', DIRECT);
    await assertSucceeds(updateDoc(ref, { 'memberState.ana.readAt': serverTimestamp(), 'unread.ana': 0 }));
    await assertSucceeds(updateDoc(ref, { 'typing.ana': serverTimestamp() }));
    await assertFails(updateDoc(ref, { 'memberState.beto.readAt': serverTimestamp() }));
    await assertFails(updateDoc(ref, { 'unread.ana': 5 }));
    await assertFails(updateDoc(ref, { 'unread.beto': 0 }));
  });

  it('último mensaje no puede suplantar al remitente', async () => {
    await assertFails(updateDoc(doc(db('ana'), 'chats', DIRECT), {
      lastMessage: { id: 'z', senderId: 'beto', type: 'text', preview: 'x' }, lastMessageAt: serverTimestamp(),
    }));
  });

  it('administración de grupo', async () => {
    await assertSucceeds(updateDoc(doc(db('ana'), 'chats', 'grupo1'),
      { members: arrayUnion('carla'), title: 'Equipo 2', updatedBy: 'ana' }));
    await assertFails(updateDoc(doc(db('beto'), 'chats', 'grupo1'), { title: 'Hackeado', updatedBy: 'beto' }));
    await assertFails(updateDoc(doc(db('ana'), 'chats', DIRECT), { title: 'X' }));
  });

  it('un miembro puede salir del grupo pero no expulsar a otros', async () => {
    await assertFails(updateDoc(doc(db('beto'), 'chats', 'grupo1'), { members: ['beto'], admins: [], updatedBy: 'beto' }));
    await assertSucceeds(updateDoc(doc(db('beto'), 'chats', 'grupo1'), { members: ['ana'], admins: ['ana'], updatedBy: 'beto' }));
  });

  it('los mensajes no se borran físicamente desde el cliente', async () => {
    const d = db('beto');
    await assertFails(writeBatch(d).delete(doc(d, `chats/${DIRECT}/messages/m1`)).commit());
  });

  // Escrituras exactamente como las hace la app (FirestoreMessageRepository /
  // FirestoreChatRepository): si cambian allí, deben seguir pasando aquí.
  it('escrituras reales del cliente', async () => {
    const d = db('ana');
    const b = writeBatch(d);
    b.set(doc(d, `chats/${DIRECT}/messages/m3`), {
      ...textMessage('ana'),
      replyTo: { messageId: 'm1', senderId: 'beto', preview: 'Hola', type: 'text' },
    });
    b.update(doc(d, 'chats', DIRECT), {
      lastMessage: { id: 'm3', senderId: 'ana', type: 'text', preview: 'Hola', createdAt: serverTimestamp() },
      lastMessageAt: serverTimestamp(),
      'memberState.ana.readAt': serverTimestamp(),
      'memberState.ana.deliveredAt': serverTimestamp(),
      'typing.ana': deleteField(),
    });
    await assertSucceeds(b.commit());

    const chat = doc(d, 'chats', DIRECT);
    await assertSucceeds(updateDoc(chat, { 'typing.ana': serverTimestamp() }));
    await assertSucceeds(updateDoc(chat, { 'typing.ana': deleteField() }));
    await assertSucceeds(updateDoc(chat, { 'memberState.ana.deliveredAt': serverTimestamp() }));
    await assertSucceeds(updateDoc(chat, {
      'memberState.ana.deliveredAt': serverTimestamp(),
      'memberState.ana.readAt': serverTimestamp(),
      'unread.ana': 0,
    }));
    // Fijar en chat directo: cualquiera de los dos.
    await assertSucceeds(updateDoc(doc(db('beto'), 'chats', DIRECT), { pinnedMessageIds: arrayUnion('m1') }));
    await assertSucceeds(updateDoc(chat, { pinnedMessageIds: arrayRemove('m1') }));
    // En grupos solo administradores.
    await assertFails(updateDoc(doc(db('beto'), 'chats', 'grupo1'), { pinnedMessageIds: arrayUnion('m1') }));

    // Eliminar para todos (como lo envía la app).
    await assertSucceeds(updateDoc(doc(db('beto'), `chats/${DIRECT}/messages/m1`), {
      deletedForAll: true, text: null, attachment: null, keywords: [], reactions: {},
    }));
    // Quitar reacción propia.
    await assertSucceeds(updateDoc(doc(d, `chats/${DIRECT}/messages/m3`), { 'reactions.ana': '👍' }));
    await assertSucceeds(updateDoc(doc(d, `chats/${DIRECT}/messages/m3`), { 'reactions.ana': deleteField() }));
  });

  it('abrir chat directo: se puede comprobar si existe', async () => {
    await assertSucceeds(getDoc(doc(db('ana'), 'chats', 'direct_ana_carla')));
    await assertFails(getDoc(doc(db('carla'), 'chats', DIRECT)));
  });

  it('ajustes privados por chat y destacados', async () => {
    const d = db('ana');
    await assertSucceeds(setDoc(doc(d, `users/ana/chatSettings/${DIRECT}`), {
      muted: true, mutedUntil: null, archived: false, pinned: true, pinnedAt: Timestamp.now(),
    }));
    await assertFails(setDoc(doc(d, `users/beto/chatSettings/${DIRECT}`), {
      muted: true, mutedUntil: null, archived: false, pinned: false, pinnedAt: null,
    }));
    await assertSucceeds(setDoc(doc(d, 'users/ana/starred/m1'), { chatId: DIRECT, starredAt: serverTimestamp() }));
    await assertFails(setDoc(doc(d, 'users/beto/starred/m1'), { chatId: DIRECT, starredAt: serverTimestamp() }));
  });
});

describe('grupos y canales', () => {
  before(async () => { env = await createEnv(); });
  after(async () => { await env.cleanup(); });
  beforeEach(async () => {
    await env.clearFirestore();
    await seedBase();
    await seed(env, async (fs) => {
      await setDoc(doc(fs, 'chats', 'publico'), {
        ...newChat({ type: 'channel', members: ['ana'], admins: ['ana'], title: 'Tech',
          isPublic: true, searchKeys: ['t', 'te', 'tec', 'tech'], updatedBy: 'ana' }),
        createdAt: Timestamp.now(), lastMessageAt: Timestamp.now(),
      });
      await setDoc(doc(fs, 'chats/publico/messages/p1'), { ...textMessage('ana'), createdAt: Timestamp.now() });
    });
  });

  it('crea grupo y canal como lo hace la app', async () => {
    await assertSucceeds(setDoc(doc(db('ana'), 'chats', 'g9'), newChat({
      type: 'group', members: ['ana', 'beto'], admins: ['ana'], title: 'Amigos',
      isPublic: false, searchKeys: [], updatedBy: 'ana',
    })));
    await assertSucceeds(setDoc(doc(db('ana'), 'chats', 'c9'), newChat({
      type: 'channel', members: ['ana'], admins: ['ana'], title: 'Noticias',
      isPublic: true, searchKeys: ['n', 'no'], updatedBy: 'ana',
    })));
    // Un grupo no puede ser público ni firmar con otro usuario.
    await assertFails(setDoc(doc(db('ana'), 'chats', 'g10'), newChat({
      type: 'group', members: ['ana', 'beto'], admins: ['ana'], title: 'X', isPublic: true,
    })));
    await assertFails(setDoc(doc(db('ana'), 'chats', 'g11'), newChat({
      type: 'group', members: ['ana', 'beto'], admins: ['ana'], title: 'X', updatedBy: 'beto',
    })));
  });

  it('los cambios de miembros exigen updatedBy propio', async () => {
    await assertFails(updateDoc(doc(db('ana'), 'chats', 'grupo1'), { members: arrayUnion('carla') }));
    await assertFails(updateDoc(doc(db('ana'), 'chats', 'grupo1'), { members: arrayUnion('carla'), updatedBy: 'beto' }));
    await assertSucceeds(updateDoc(doc(db('ana'), 'chats', 'grupo1'), { members: arrayUnion('carla'), updatedBy: 'ana' }));
    // Fijar mensajes no necesita firma.
    await assertSucceeds(updateDoc(doc(db('ana'), 'chats', 'grupo1'), { pinnedMessageIds: ['m1'] }));
  });

  it('el administrador nombra y expulsa; no puede quedar sin administradores', async () => {
    await assertSucceeds(updateDoc(doc(db('ana'), 'chats', 'grupo1'), { admins: arrayUnion('beto'), updatedBy: 'ana' }));
    await assertSucceeds(updateDoc(doc(db('ana'), 'chats', 'grupo1'),
      { members: arrayRemove('beto'), admins: arrayRemove('beto'), updatedBy: 'ana' }));
    await assertFails(updateDoc(doc(db('ana'), 'chats', 'grupo1'), { admins: [], updatedBy: 'ana' }));
  });

  it('el único administrador sale cediendo la administración', async () => {
    await assertSucceeds(updateDoc(doc(db('ana'), 'chats', 'grupo1'),
      { members: ['beto'], admins: ['beto'], updatedBy: 'ana' }));
  });

  it('canal público: lo lee y busca cualquiera, se une a sí mismo', async () => {
    const carla = db('carla');
    await assertSucceeds(getDoc(doc(carla, 'chats', 'publico')));
    await assertSucceeds(getDoc(doc(carla, 'chats/publico/messages/p1')));
    await assertSucceeds(getDocs(query(collection(carla, 'chats'),
      where('type', '==', 'channel'), where('isPublic', '==', true), where('searchKeys', 'array-contains', 'tech'))));
    // Unirse: solo añadirse a uno mismo.
    await assertFails(updateDoc(doc(carla, 'chats', 'publico'), { members: arrayUnion('carla', 'beto'), updatedBy: 'carla' }));
    await assertFails(updateDoc(doc(carla, 'chats', 'publico'), { members: arrayUnion('carla'), admins: arrayUnion('carla'), updatedBy: 'carla' }));
    await assertSucceeds(updateDoc(doc(carla, 'chats', 'publico'), { members: arrayUnion('carla'), updatedBy: 'carla' }));
    // Ya suscrita, no publica (solo administradores).
    await assertFails(setDoc(doc(carla, 'chats/publico/messages/p2'), textMessage('carla')));
  });

  it('canal privado y grupos no son legibles ni unibles desde fuera', async () => {
    await assertFails(getDoc(doc(db('carla'), 'chats', 'canal1')));
    await assertFails(updateDoc(doc(db('carla'), 'chats', 'canal1'), { members: arrayUnion('carla'), updatedBy: 'carla' }));
    await assertFails(updateDoc(doc(db('carla'), 'chats', 'grupo1'), { members: arrayUnion('carla'), updatedBy: 'carla' }));
    await assertFails(getDocs(query(collection(db('carla'), 'chats'), where('type', '==', 'channel'))));
  });
});
