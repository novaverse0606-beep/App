// Pruebas de integración contra Firebase Emulator Suite (proyecto demo).
import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, getApps, deleteApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { getDatabase } from 'firebase-admin/database';
import { getStorage } from 'firebase-admin/storage';

const PROJECT = 'demo-zync';
const AUTH = 'http://127.0.0.1:9099';
const FUNCTIONS = `http://127.0.0.1:5001/${PROJECT}/us-central1`;

if (!getApps().length) {
  initializeApp({
    projectId: PROJECT,
    databaseURL: `http://127.0.0.1:9000?ns=${PROJECT}-default-rtdb`,
    storageBucket: `${PROJECT}.appspot.com`,
  });
}
const db = getFirestore();
const rtdb = getDatabase();

// Cierra las conexiones del Admin SDK para que el proceso termine.
after(async () => {
  rtdb.goOffline();
  await Promise.all(getApps().map((app) => deleteApp(app)));
});

async function signUp(email) {
  const res = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake`, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password: 'secreto123', returnSecureToken: true }),
  });
  const body = await res.json();
  return { uid: body.localId, idToken: body.idToken };
}

async function call(name, idToken, data = {}) {
  const res = await fetch(`${FUNCTIONS}/${name}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...(idToken ? { authorization: `Bearer ${idToken}` } : {}) },
    body: JSON.stringify({ data }),
  });
  return { status: res.status, body: await res.json() };
}

async function eventually(check, { timeout = 15000 } = {}) {
  const start = Date.now();
  for (;;) {
    try { return await check(); } catch (e) {
      if (Date.now() - start > timeout) throw e;
      await new Promise((r) => setTimeout(r, 300));
    }
  }
}

describe('deleteAccount', () => {
  let ana, beto;
  before(async () => {
    ana = await signUp(`ana${Date.now()}@zync.test`);
    beto = await signUp(`beto${Date.now()}@zync.test`);
    await db.doc(`users/${ana.uid}`).set({ username: 'ana_del', displayName: 'Ana' });
    await db.doc('usernames/ana_del').set({ uid: ana.uid });
    await db.doc(`users/${ana.uid}/private/settings`).set({ privacy: { lastSeen: 'everyone' } });
    await db.doc(`users/${ana.uid}/contacts/${beto.uid}`).set({ addedAt: Timestamp.now() });
    await db.doc(`aiMemory/${ana.uid}/entries/m1`).set({ text: 'x' });
    await db.doc(`notifications/${ana.uid}/items/n1`).set({ read: false });
    await db.doc('stories/s1').set({ authorId: ana.uid });
    await db.doc('stories/s1/viewers/v1').set({ viewedAt: Timestamp.now() });
    await db.doc('chats/g1').set({ type: 'group', members: [ana.uid, beto.uid], admins: [ana.uid],
      memberState: { [ana.uid]: {} }, typing: {}, unread: { [ana.uid]: 2 } });
    await db.doc('chats/solo').set({ type: 'group', members: [ana.uid], admins: [ana.uid] });
    await db.doc('chats/solo/messages/m1').set({ text: 'hola' });
    await db.doc(`chats/d1`).set({ type: 'direct', members: [ana.uid, beto.uid], admins: [] });
    await getStorage().bucket().file(`users/${ana.uid}/avatar/a.jpg`).save('img');
  });

  it('rechaza llamadas sin sesión', async () => {
    const r = await call('deleteAccount');
    assert.equal(r.status, 401);
  });

  it('borra cuenta y datos, sale de grupos y conserva chats directos', async () => {
    const r = await call('deleteAccount', ana.idToken);
    assert.equal(r.status, 200, JSON.stringify(r.body));

    for (const path of [`users/${ana.uid}`, 'usernames/ana_del', `users/${ana.uid}/private/settings`,
      `users/${ana.uid}/contacts/${beto.uid}`, `aiMemory/${ana.uid}/entries/m1`,
      `notifications/${ana.uid}/items/n1`, 'stories/s1', 'stories/s1/viewers/v1',
      'chats/solo', 'chats/solo/messages/m1']) {
      assert.equal((await db.doc(path).get()).exists, false, path);
    }
    const group = (await db.doc('chats/g1').get()).data();
    assert.deepEqual(group.members, [beto.uid]);
    assert.deepEqual(group.admins, [beto.uid], 'se promueve un nuevo admin');
    assert.equal(group.unread[ana.uid], undefined);
    assert.equal((await db.doc('chats/d1').get()).exists, true);

    const [files] = await getStorage().bucket().getFiles({ prefix: `users/${ana.uid}/` });
    assert.equal(files.length, 0);
    await assert.rejects(getAuth().getUser(ana.uid));
    assert.ok(await getAuth().getUser(beto.uid));
  });
});

describe('presencia', () => {
  it('refleja en línea y respeta la privacidad', async () => {
    const uid = `p${Date.now()}`;
    const t = Date.now();
    await rtdb.ref(`status/${uid}`).set({ state: 'online', lastChanged: t });
    await eventually(async () => {
      const p = (await db.doc(`presence/${uid}`).get()).data();
      assert.equal(p?.online, true);
      assert.equal(p.lastSeen.toMillis(), t);
    });

    await db.doc(`users/${uid}/private/settings`).set({ privacy: { lastSeen: 'nobody' } });
    await eventually(async () => {
      const p = (await db.doc(`presence/${uid}`).get()).data();
      assert.equal(p?.online, false);
      assert.equal(p.lastSeen, null);
    });

    await rtdb.ref(`status/${uid}`).remove();
    await eventually(async () => {
      assert.equal((await db.doc(`presence/${uid}`).get()).exists, false);
    });
  });
});

describe('mensajes', () => {
  it('cuenta no leídos para los demás miembros', async () => {
    const chat = `c${Date.now()}`;
    await db.doc(`chats/${chat}`).set({ type: 'group', members: ['a', 'b', 'c'], admins: ['a'], unread: {} });
    await db.doc(`chats/${chat}/messages/m1`).set({ senderId: 'a', type: 'text', text: 'hola' });
    await db.doc(`chats/${chat}/messages/m2`).set({ senderId: 'a', type: 'text', text: 'otra' });
    await eventually(async () => {
      const unread = (await db.doc(`chats/${chat}`).get()).get('unread');
      assert.deepEqual(unread, { b: 2, c: 2 });
    });
  });

  it('actualiza la vista previa al editar y borra el adjunto al eliminar', async () => {
    const chat = `e${Date.now()}`;
    const path = `chats/${chat}/images/x.jpg`;
    await getStorage().bucket().file(path).save('img');
    await db.doc(`chats/${chat}`).set({ type: 'direct', members: ['a', 'b'], admins: [],
      lastMessage: { id: 'm1', senderId: 'a', type: 'text', preview: 'hola' } });
    await db.doc(`chats/${chat}/messages/m1`).set({ senderId: 'a', type: 'text', text: 'hola', enc: 'none' });
    await db.doc(`chats/${chat}/messages/m1`).update({ text: '  hola\n  de nuevo ' });
    await eventually(async () => {
      assert.equal((await db.doc(`chats/${chat}`).get()).get('lastMessage.preview'), 'hola de nuevo');
    });

    await db.doc(`chats/${chat}/messages/m2`).set({ senderId: 'b', type: 'image', text: null, enc: 'none',
      attachment: { storagePath: path, url: 'u', sizeBytes: 3 } });
    await db.doc(`chats/${chat}`).update({ 'lastMessage.id': 'm2', 'lastMessage.preview': '📷 Foto' });
    await db.doc(`chats/${chat}/messages/m2`).update({ deletedForAll: true, text: null, attachment: null });
    await eventually(async () => {
      assert.equal((await db.doc(`chats/${chat}`).get()).get('lastMessage.preview'), 'Mensaje eliminado');
      const [exists] = await getStorage().bucket().file(path).exists();
      assert.equal(exists, false);
    });
  });
});

describe('grupos', () => {
  const systemMessages = async (chat) => {
    const snap = await db.collection(`chats/${chat}/messages`).where('type', '==', 'system').get();
    return snap.docs.map((d) => d.data()).sort((a, b) => a.createdAt.toMillis() - b.createdAt.toMillis());
  };

  it('registra creación, altas, salidas y renombres como avisos', async () => {
    const chat = `g${Date.now()}`;
    await db.doc('users/ga').set({ displayName: 'Ana' });
    await db.doc('users/gb').set({ displayName: 'Beto' });
    await db.doc('users/gc').set({ displayName: 'Carla' });
    await db.doc(`chats/${chat}`).set({ type: 'group', title: 'Equipo', members: ['ga', 'gb'], admins: ['ga'],
      createdBy: 'ga', updatedBy: 'ga', createdAt: Timestamp.now(), unread: {} });
    await eventually(async () => {
      const msgs = await systemMessages(chat);
      assert.equal(msgs.length, 1);
      assert.equal(msgs[0].system.action, 'created');
      assert.equal((await db.doc(`chats/${chat}`).get()).get('lastMessage.preview'), 'Ana creó el grupo «Equipo»');
    });

    await db.doc(`chats/${chat}`).update({ members: ['ga', 'gb', 'gc'], updatedBy: 'ga' });
    await eventually(async () => {
      const msgs = await systemMessages(chat);
      assert.equal(msgs.at(-1).system.action, 'added');
      assert.deepEqual(msgs.at(-1).system.targets, ['gc']);
      assert.equal((await db.doc(`chats/${chat}`).get()).get('lastMessage.preview'), 'Ana añadió a Carla');
    });

    // El único administrador sale y cede la administración.
    await db.doc(`chats/${chat}`).update({ members: ['gb', 'gc'], admins: ['gb'], updatedBy: 'ga', title: 'Equipo 2' });
    await eventually(async () => {
      const actions = (await systemMessages(chat)).map((m) => m.system.action);
      assert.deepEqual(actions.slice(2).sort(), ['left', 'promoted', 'renamed']);
    });
    // Los avisos no suman no leídos.
    const unread = (await db.doc(`chats/${chat}`).get()).get('unread');
    assert.deepEqual(unread, {});
  });

  it('en canales no avisa de suscripciones', async () => {
    const chat = `ch${Date.now()}`;
    await db.doc(`chats/${chat}`).set({ type: 'channel', title: 'Tech', members: ['ga'], admins: ['ga'],
      isPublic: true, createdBy: 'ga', updatedBy: 'ga', createdAt: Timestamp.now() });
    await eventually(async () => assert.equal((await systemMessages(chat)).length, 1));
    await db.doc(`chats/${chat}`).update({ members: ['ga', 'gb'], updatedBy: 'gb' });
    await db.doc(`chats/${chat}`).update({ description: 'Noticias', updatedBy: 'ga' });
    await eventually(async () => {
      const actions = (await systemMessages(chat)).map((m) => m.system.action);
      assert.deepEqual(actions, ['created', 'descriptionChanged']);
    });
  });
});

describe('historias', () => {
  it('al borrar una historia elimina su foto y visualizaciones', async () => {
    const id = `s${Date.now()}`;
    const path = `stories/autor/${id}.jpg`;
    await getStorage().bucket().file(path).save('img');
    await db.doc(`stories/${id}`).set({ authorId: 'autor', type: 'image', mediaPath: path,
      expiresAt: Timestamp.fromMillis(Date.now() + 3600e3) });
    await db.doc(`stories/${id}/viewers/v1`).set({ viewedAt: Timestamp.now() });
    await db.doc(`stories/${id}`).delete();
    await eventually(async () => {
      const [exists] = await getStorage().bucket().file(path).exists();
      assert.equal(exists, false);
      assert.equal((await db.collection(`stories/${id}/viewers`).get()).size, 0);
    });
  });

  it('la limpieza borra solo las caducadas', async () => {
    const { deleteExpiredStories } = await import('../lib/stories.js');
    const old = `old${Date.now()}`;
    const fresh = `new${Date.now()}`;
    await db.doc(`stories/${old}`).set({ authorId: 'x', expiresAt: Timestamp.fromMillis(Date.now() - 1000) });
    await db.doc(`stories/${fresh}`).set({ authorId: 'x', expiresAt: Timestamp.fromMillis(Date.now() + 3600e3) });
    assert.ok((await deleteExpiredStories()) >= 1);
    assert.equal((await db.doc(`stories/${old}`).get()).exists, false);
    assert.equal((await db.doc(`stories/${fresh}`).get()).exists, true);
  });
});

describe('notificaciones', () => {
  const sfx = Date.now();
  const ana = `na${sfx}`;
  const beto = `nb${sfx}`;
  const carla = `nc${sfx}`;
  const pushesTo = async (uid) =>
    (await db.collection('_emulatorPush').where('uid', '==', uid).get()).docs.map((d) => d.data());
  const items = async (uid) =>
    Object.fromEntries((await db.collection(`notifications/${uid}/items`).get()).docs.map((d) => [d.id, d.data()]));

  before(async () => {
    for (const [uid, name] of [[ana, 'Ana'], [beto, 'Beto'], [carla, 'Carla']]) {
      await db.doc(`users/${uid}`).set({ username: uid, displayName: name });
      await db.doc(`users/${uid}/devices/d1`).set({ platform: 'android', fid: `fid-${uid}` });
    }
    // Carla no quiere vista previa.
    await db.doc(`users/${carla}/private/settings`).set({ notifications: { preview: false } });
  });

  it('push de mensaje directo con vista previa y respeta silenciados', async () => {
    const chat = `nd${sfx}`;
    await db.doc(`chats/${chat}`).set({ type: 'direct', members: [ana, beto], admins: [] });
    await db.doc(`chats/${chat}/messages/m1`).set({ senderId: ana, type: 'text', text: 'Hola Beto', enc: 'none' });
    await eventually(async () => {
      const p = (await pushesTo(beto)).filter((x) => x.data.chatId === chat);
      assert.equal(p.length, 1);
      assert.equal(p[0].title, 'Ana');
      assert.equal(p[0].body, 'Hola Beto');
      assert.deepEqual(p[0].data, { type: 'message', chatId: chat, messageId: 'm1', actorId: ana });
      assert.equal(p[0].fid, `fid-${beto}`);
    });
    // Ana no recibe su propio mensaje.
    assert.equal((await pushesTo(ana)).filter((x) => x.data.chatId === chat).length, 0);

    // Beto silencia el chat: ya no recibe push (sí suma no leídos).
    await db.doc(`users/${beto}/chatSettings/${chat}`).set({ muted: true, mutedUntil: null });
    await db.doc(`chats/${chat}/messages/m2`).set({ senderId: ana, type: 'text', text: '¿Hola?', enc: 'none' });
    await eventually(async () => assert.equal((await db.doc(`chats/${chat}`).get()).get(`unread.${beto}`), 2));
    await new Promise((r) => setTimeout(r, 1000));
    assert.equal((await pushesTo(beto)).filter((x) => x.data.chatId === chat).length, 1);
  });

  it('grupo: título con remitente, sin vista previa si se desactivó y aviso de alta', async () => {
    const chat = `ng${sfx}`;
    await db.doc(`chats/${chat}`).set({ type: 'group', title: 'Equipo', members: [ana, beto, carla], admins: [ana],
      createdBy: ana, updatedBy: ana, createdAt: Timestamp.now() });
    await eventually(async () => {
      assert.equal((await items(beto))[`group_added_${chat}`]?.type, 'group_added');
      assert.equal((await items(carla))[`group_added_${chat}`]?.title, 'Equipo');
      assert.equal((await items(ana))[`group_added_${chat}`], undefined);
    });
    await db.doc(`chats/${chat}/messages/g1`).set({ senderId: beto, type: 'text', text: 'Reunión a las 5', enc: 'none' });
    await eventually(async () => {
      const toAna = (await pushesTo(ana)).filter((x) => x.data.type === 'message' && x.data.chatId === chat);
      const toCarla = (await pushesTo(carla)).filter((x) => x.data.type === 'message' && x.data.chatId === chat);
      assert.equal(toAna[0]?.title, 'Beto · Equipo');
      assert.equal(toAna[0]?.body, 'Reunión a las 5');
      assert.equal(toCarla[0]?.body, 'Nuevo mensaje');
    });
  });

  it('reacciones y respuestas a historias van a Actividad', async () => {
    const chat = `nr${sfx}`;
    await db.doc(`chats/${chat}`).set({ type: 'direct', members: [ana, beto], admins: [] });
    await db.doc(`chats/${chat}/messages/r1`).set({ senderId: ana, type: 'text', text: 'Foto nueva', enc: 'none', reactions: {} });
    await db.doc(`chats/${chat}/messages/r1`).update({ [`reactions.${beto}`]: '🔥' });
    const id = `reaction_r1_${beto}`;
    await eventually(async () => {
      const item = (await items(ana))[id];
      assert.equal(item?.emoji, '🔥');
      assert.equal(item?.preview, 'Foto nueva');
      assert.equal(item?.read, false);
      const p = (await pushesTo(ana)).filter((x) => x.data.type === 'reaction' && x.data.chatId === chat);
      assert.equal(p[0]?.body, 'Beto reaccionó 🔥 a tu mensaje: Foto nueva');
    });
    // Quitar la reacción borra el aviso.
    await db.doc(`chats/${chat}/messages/r1`).update({ reactions: {} });
    await eventually(async () => assert.equal((await items(ana))[id], undefined));

    // Beto responde a una historia de Ana.
    await db.doc(`chats/${chat}/messages/s1`).set({ senderId: beto, type: 'text', text: '¡Qué lugar!', enc: 'none',
      replyTo: { messageId: 'st1', senderId: ana, storyId: 'st1', preview: 'Playa', type: 'image' } });
    await eventually(async () => {
      const item = (await items(ana))['story_reply_s1'];
      assert.equal(item?.type, 'story_reply');
      assert.equal(item?.storyId, 'st1');
      assert.equal(item?.preview, '¡Qué lugar!');
    });
  });

  it('contacto nuevo y preferencias de actividad', async () => {
    await db.doc(`users/${ana}/contacts/${beto}`).set({ addedAt: Timestamp.now() });
    await eventually(async () => {
      assert.equal((await items(beto))[`contact_added_${ana}`]?.actorId, ana);
      const p = (await pushesTo(beto)).filter((x) => x.data.type === 'contact_added');
      assert.equal(p[0]?.body, 'Ana te agregó a sus contactos');
    });
    // Carla desactiva Actividad: guarda el aviso pero no envía push.
    await db.doc(`users/${carla}/private/settings`).set({ notifications: { activity: false } }, { merge: true });
    await db.doc(`users/${ana}/contacts/${carla}`).set({ addedAt: Timestamp.now() });
    await eventually(async () => assert.ok((await items(carla))[`contact_added_${ana}`]));
    await new Promise((r) => setTimeout(r, 1000));
    assert.equal((await pushesTo(carla)).filter((x) => x.data.type === 'contact_added').length, 0);
  });

  it('preferencias y silencios (funciones puras)', async () => {
    const { isMuted, prefsFrom } = await import('../lib/notifications.js');
    assert.equal(isMuted({ muted: true, mutedUntil: Timestamp.fromMillis(Date.now() - 1000) }), false);
    assert.equal(isMuted({ muted: true, mutedUntil: null }), true);
    assert.equal(isMuted(undefined), false);
    assert.deepEqual(prefsFrom({ groups: false, x: 1 }), { messages: true, groups: false, activity: true, preview: true });
  });
});

describe('AI_CORE', () => {
  let ana, beto;
  const chat = `ai${Date.now()}`;
  const aiDoc = (extra = {}) => ({ enabled: true, learningEnabled: true, transcriptionEnabled: false,
    authorizedChatIds: [chat], includeOthersMessages: false, updatedAt: Timestamp.now(), ...extra });
  const entries = async (uid) => (await db.collection(`aiMemory/${uid}/entries`).get()).docs.map((d) => d.data());

  before(async () => {
    ana = await signUp(`aiana${Date.now()}@zync.test`);
    beto = await signUp(`aibeto${Date.now()}@zync.test`);
    await db.doc(`chats/${chat}`).set({ type: 'direct', members: [ana.uid, beto.uid], admins: [] });
    const msgs = [
      [ana.uid, 'Me gusta el café de especialidad', 'none'],
      [beto.uid, 'Me gusta el fútbol', 'none'],
      [ana.uid, 'Trabajo como diseñadora en Lima', 'none'],
      [ana.uid, 'Me encanta un secreto cifrado', 'signal'],
      [ana.uid, 'ok', 'none'],
    ];
    for (const [i, [sender, text, enc]] of msgs.entries()) {
      await db.doc(`chats/${chat}/messages/m${i}`).set({ senderId: sender, type: 'text', text, enc,
        deletedForAll: false, deletedFor: [], createdAt: Timestamp.fromMillis(Date.now() - (10 - i) * 1000) });
    }
  });

  it('exige sesión y consentimiento', async () => {
    assert.equal((await call('aiAsk', null, { question: 'hola' })).status, 401);
    const r = await call('aiAsk', ana.idToken, { question: 'hola' });
    assert.equal(r.body.error.status, 'FAILED_PRECONDITION');
  });

  it('aprende solo de mensajes propios, sin cifrar, de chats autorizados', async () => {
    await db.doc(`users/${ana.uid}/private/ai`).set(aiDoc());
    const r = await call('aiLearn', ana.idToken, { chatId: chat });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.result.added, 2);
    const texts = (await entries(ana.uid)).map((e) => e.text).sort();
    assert.deepEqual(texts, ['El usuario dijo: Me gusta el café de especialidad', 'El usuario dijo: Trabajo como diseñadora en Lima']);
    const entry = (await entries(ana.uid))[0];
    assert.equal(entry.source.chatId, chat);
    assert.ok(Array.isArray(entry.embedding) && entry.embedding.length > 0);
    // El cursor evita reprocesar.
    assert.equal((await call('aiLearn', ana.idToken, { chatId: chat })).body.result.processed, 0);
    // Chat no autorizado o ajeno.
    const other = await call('aiLearn', ana.idToken, { chatId: 'otro' });
    assert.equal(other.body.error.status, 'PERMISSION_DENIED');
    // Beto no activó nada: no se aprende de su lado.
    assert.equal((await call('aiLearn', beto.idToken, { chatId: chat })).body.error.status, 'FAILED_PRECONDITION');
  });

  it('responde con los recuerdos relevantes y permite añadir uno', async () => {
    const added = await call('aiRemember', ana.idToken, { text: 'Prefiero las reuniones por la mañana' });
    assert.equal(added.body.result.added, 1);
    const r = await call('aiAsk', ana.idToken, { question: '¿Qué café me gusta?', history: [{ role: 'user', content: 'hola' }] });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.match(r.body.result.answer, /café de especialidad/);
    assert.ok(r.body.result.memoryIds.length >= 1);
    const used = await db.doc(`aiMemory/${ana.uid}/entries/${r.body.result.memoryIds[0]}`).get();
    assert.ok(used.get('lastUsedAt'));
    assert.equal((await call('aiRemember', ana.idToken, { text: 'x' })).body.error.status, 'INVALID_ARGUMENT');
  });

  it('transcribe notas de voz con la transcripción activada', async () => {
    await db.doc(`chats/${chat}/messages/v1`).set({ senderId: beto.uid, type: 'voice', text: null, enc: 'none',
      deletedForAll: false, deletedFor: [], createdAt: Timestamp.now(),
      attachment: { storagePath: `chats/${chat}/voice/v1.m4a`, durationMs: 4000 } });
    const off = await call('transcribeVoice', ana.idToken, { chatId: chat, messageId: 'v1' });
    assert.equal(off.body.error.status, 'FAILED_PRECONDITION');
    await db.doc(`users/${ana.uid}/private/ai`).set(aiDoc({ transcriptionEnabled: true }));
    const r = await call('transcribeVoice', ana.idToken, { chatId: chat, messageId: 'v1' });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.result.status, 'done');
    const t = (await db.doc(`chats/${chat}/messages/v1`).get()).get('transcript');
    assert.equal(t.status, 'done');
    assert.equal(t.text, 'Transcripción de prueba de v1.m4a');
  });

  it('política y similitud (funciones puras)', async () => {
    const { cosine, learnableText, settingsFrom } = await import('../lib/ai/core.js');
    assert.equal(cosine([1, 0], [1, 0]), 1);
    assert.equal(cosine([1, 0], [0, 1]), 0);
    const s = settingsFrom({ enabled: true, includeOthersMessages: false });
    assert.equal(learnableText({ senderId: 'b', type: 'text', text: 'hola amigo' }, 'a', s), null);
    assert.equal(learnableText({ senderId: 'a', type: 'text', text: 'hola amigo', deletedFor: ['a'] }, 'a', s), null);
    assert.equal(learnableText({ senderId: 'a', type: 'voice', transcript: { status: 'done', text: 'audio' } }, 'a', s), 'audio');
  });
});

describe('Etapa 9: escala', () => {
  const sfx = Date.now();
  const ana = `sa${sfx}`;
  const beto = `sb${sfx}`;
  const carla = `sc${sfx}`;
  // Las Functions del emulador escriben en la base de datos por defecto del
  // proyecto demo (`ns=demo-zync`): se consulta por REST como administrador.
  const fnUrl = (path) => `http://127.0.0.1:9000/${path}.json?ns=${PROJECT}`;
  const owner = { authorization: 'Bearer owner' };
  const fnGet = async (path) => (await fetch(fnUrl(path), { headers: owner })).json();
  const fnSet = (path, value) => fetch(fnUrl(path), { method: 'PUT', headers: owner, body: JSON.stringify(value) });
  const members = async (chat) => (await fnGet(`chatMembers/${chat}`)) ?? {};

  before(async () => {
    for (const [uid, name] of [[ana, 'Ana'], [beto, 'Beto'], [carla, 'Carla']]) {
      await db.doc(`users/${uid}`).set({ username: uid, displayName: name });
      await db.doc(`users/${uid}/devices/d1`).set({ platform: 'android', fid: `fid-${uid}` });
    }
  });

  it('refleja los miembros en Realtime Database y limpia "escribiendo" de quien sale', async () => {
    const chat = `sg${sfx}`;
    const ref = db.doc(`chats/${chat}`);
    await ref.set({ type: 'group', title: 'G', members: [ana, beto], admins: [ana], createdBy: ana, updatedBy: ana });
    await eventually(async () => assert.deepEqual(await members(chat), { [ana]: true, [beto]: true }));

    await fnSet(`typing/${chat}/${beto}`, Date.now());
    await ref.update({ members: [ana, carla], updatedBy: ana });
    await eventually(async () => {
      assert.deepEqual(await members(chat), { [ana]: true, [carla]: true });
      assert.equal(await fnGet(`typing/${chat}/${beto}`), null);
    });

    await fnSet(`typing/${chat}/${ana}`, Date.now());
    await db.recursiveDelete(ref);
    await eventually(async () => {
      assert.equal(await fnGet(`chatMembers/${chat}`), null);
      assert.equal(await fnGet(`typing/${chat}`), null);
    });
  });

  it('canal público: push por temas, no por dispositivo; canal privado: por dispositivo', async () => {
    const pub = `sp${sfx}`;
    const priv = `sq${sfx}`;
    for (const [id, isPublic] of [[pub, true], [priv, false]]) {
      await db.doc(`chats/${id}`).set({ type: 'channel', title: 'Noticias', isPublic, members: [ana, beto, carla],
        admins: [ana], createdBy: ana, updatedBy: ana });
      await db.doc(`chats/${id}/messages/p1`).set({ senderId: ana, type: 'text', text: 'Hoy hay novedades', enc: 'none' });
    }
    const pushes = async (chat) =>
      (await db.collection('_emulatorPush').get()).docs.map((d) => d.data()).filter((p) => p.data?.chatId === chat);
    await eventually(async () => {
      const p = await pushes(pub);
      assert.deepEqual(p.map((x) => x.topic).sort(), [`ch_${pub}_n`, `ch_${pub}_p`]);
      assert.equal(p.find((x) => x.topic.endsWith('_p')).body, 'Hoy hay novedades');
      assert.equal(p.find((x) => x.topic.endsWith('_n')).body, 'Nuevo mensaje');
      assert.ok(p.every((x) => x.uid === undefined), 'sin envíos por dispositivo');
      assert.equal((await db.doc(`chats/${pub}`).get()).get(`unread.${beto}`), 1);
    });
    await eventually(async () => {
      const p = await pushes(priv);
      assert.deepEqual(p.map((x) => x.uid).sort(), [beto, carla].sort());
      assert.ok(p.every((x) => x.topic === undefined));
    });
  });

  it('no leídos en lotes para canales grandes (función pura)', async () => {
    const { unreadChunks, unreadChunkSize } = await import('../lib/messages.js');
    const many = Array.from({ length: 1001 }, (_, i) => `u${i}`);
    const chunks = unreadChunks(many, 'u0');
    assert.deepEqual(chunks.map((c) => Object.keys(c).length), [unreadChunkSize, unreadChunkSize, 200]);
    assert.ok(!('unread.u0' in chunks[0]));
    const { memberUpdates } = await import('../lib/chat_members.js');
    assert.deepEqual(memberUpdates('c', ['a', 'b'], ['b', 'c']), {
      'chatMembers/c/c': true, 'chatMembers/c/a': null, 'typing/c/a': null,
    });
  });
});
