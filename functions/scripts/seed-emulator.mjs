// Datos de prueba para Firebase Emulator Suite (proyecto `demo-zync`).
//
// SOLO para probar la app en local: crea 3 cuentas, contactos, un chat, un
// grupo, un canal público y una historia. Se niega a ejecutarse contra un
// proyecto real. Uso (con los emuladores ya arrancados):
//   cd functions && npm run seed
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore, Timestamp } from 'firebase-admin/firestore';

const PROJECT = 'demo-zync';
process.env.FIRESTORE_EMULATOR_HOST ||= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ||= '127.0.0.1:9099';
if (process.env.GCLOUD_PROJECT && process.env.GCLOUD_PROJECT !== PROJECT) {
  console.error(`Este script solo funciona con el proyecto ${PROJECT} de los emuladores.`);
  process.exit(1);
}

initializeApp({ projectId: PROJECT });
const db = getFirestore();
const auth = getAuth();
const PASSWORD = 'zync1234';

// Igual que SearchKeys.prefixes en Dart.
function prefixes(...fields) {
  const out = new Set();
  for (const f of fields) {
    const norm = f.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
    for (const word of norm.split(/[^\p{L}\p{N}_.]+/u)) {
      for (let i = 1; i <= Math.min(word.length, 15); i++) out.add(word.slice(0, i));
    }
  }
  return [...out].sort();
}
const keywords = (text) => [...new Set(text.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '')
  .split(/[^\p{L}\p{N}_.]+/u).filter((w) => w.length >= 2))].slice(0, 30);

const people = [
  { uid: 'demo_ana', username: 'ana', displayName: 'Ana López', bio: 'Diseño de producto ✦' },
  { uid: 'demo_beto', username: 'beto', displayName: 'Beto Ruiz', bio: 'Siempre con música' },
  { uid: 'demo_carla', username: 'carla', displayName: 'Carla Méndez', bio: 'Noticias de tecnología' },
];

async function waitFor(check, ms = 15000) {
  const start = Date.now();
  while (!(await check())) {
    if (Date.now() - start > ms) throw new Error('Las Functions no respondieron. ¿Están los emuladores arrancados?');
    await new Promise((r) => setTimeout(r, 300));
  }
}

/** Envía un mensaje como lo hace la app (mensaje + resumen del chat). */
async function send(chatId, senderId, text) {
  const chat = db.doc(`chats/${chatId}`);
  const msg = chat.collection('messages').doc();
  const batch = db.batch();
  batch.set(msg, {
    senderId, type: 'text', text, enc: 'none', attachment: null, replyTo: null, forwardedFrom: null,
    reactions: {}, keywords: keywords(text), deletedForAll: false, deletedFor: [],
    createdAt: FieldValue.serverTimestamp(),
  });
  batch.update(chat, {
    lastMessage: { id: msg.id, senderId, type: 'text', preview: text.slice(0, 80), createdAt: FieldValue.serverTimestamp() },
    lastMessageAt: FieldValue.serverTimestamp(),
    [`memberState.${senderId}.readAt`]: FieldValue.serverTimestamp(),
    [`memberState.${senderId}.deliveredAt`]: FieldValue.serverTimestamp(),
  });
  await batch.commit();
  await new Promise((r) => setTimeout(r, 400));
}

async function newChat(id, data) {
  const ref = db.doc(`chats/${id}`);
  if ((await ref.get()).exists) return false;
  await ref.set({
    admins: [], title: null, photoUrl: null, description: null, lastMessage: null,
    createdAt: FieldValue.serverTimestamp(), lastMessageAt: FieldValue.serverTimestamp(),
    memberState: {}, unread: {}, pinnedMessageIds: [], ...data,
  });
  // Grupos y canales: espera al aviso "X creó…" para que no tape los mensajes.
  if (data.type !== 'direct') {
    await waitFor(async () => (await ref.get()).get('lastMessage.type') === 'system');
  }
  return true;
}

async function main() {
  for (const p of people) {
    try {
      await auth.createUser({ uid: p.uid, email: `${p.username}@zync.test`, password: PASSWORD, displayName: p.displayName });
    } catch (e) {
      if (e.code !== 'auth/uid-already-exists' && e.code !== 'auth/email-already-exists') throw e;
    }
    await db.doc(`users/${p.uid}`).set({
      username: p.username, displayName: p.displayName, bio: p.bio, photoUrl: null,
      createdAt: Timestamp.now(), searchKeys: prefixes(p.username, p.displayName),
    });
    await db.doc(`usernames/${p.username}`).set({ uid: p.uid });
  }
  const [ana, beto, carla] = people.map((p) => p.uid);

  for (const [a, b] of [[ana, beto], [ana, carla], [beto, ana], [carla, ana]]) {
    await db.doc(`users/${a}/contacts/${b}`).set({ addedAt: Timestamp.now() });
  }

  const direct = `direct_${[ana, beto].sort().join('_')}`;
  if (await newChat(direct, { type: 'direct', members: [ana, beto].sort(), createdBy: beto })) {
    await send(direct, beto, '¡Hola Ana! ¿Probando Zync?');
    await send(direct, ana, 'Sí, se ve muy bien en oscuro 😄');
    await send(direct, beto, '¿Quedamos mañana a las 6 para revisar el diseño?');
  }

  if (await newChat('demo_grupo', {
    type: 'group', title: 'Equipo Zync', description: 'Grupo de prueba', members: [ana, beto, carla],
    admins: [ana], createdBy: ana, updatedBy: ana,
  })) {
    await send('demo_grupo', carla, 'Subí las capturas nuevas a la carpeta compartida.');
    await send('demo_grupo', beto, 'Perfecto, las reviso esta tarde.');
  }

  if (await newChat('demo_canal', {
    type: 'channel', title: 'Novedades Zync', description: 'Canal público de prueba', isPublic: true,
    searchKeys: prefixes('Novedades Zync'), members: [carla, ana], admins: [carla], createdBy: carla, updatedBy: carla,
  })) {
    await send('demo_canal', carla, 'Bienvenidos al canal de novedades. Aquí publicaremos cada versión.');
  }

  await db.doc('stories/demo_historia').set({
    authorId: beto, type: 'text', text: 'Probando las historias de Zync', background: 0xFF1C1C1C,
    audience: 'contacts', viewerIds: [ana], createdAt: Timestamp.now(),
    expiresAt: Timestamp.fromMillis(Date.now() + 23 * 3600 * 1000),
  });

  console.log('\nDatos de prueba listos. Inicia sesión con cualquiera de estas cuentas:');
  for (const p of people) console.log(`  ${p.username}@zync.test  /  ${PASSWORD}   (${p.displayName})`);
  console.log('\nAbre la interfaz de los emuladores en http://127.0.0.1:4000 para ver los datos.');
  process.exit(0);
}

main().catch((e) => { console.error(e); process.exit(1); });
