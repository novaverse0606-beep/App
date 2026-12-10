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

async function call(name, idToken) {
  const res = await fetch(`${FUNCTIONS}/${name}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...(idToken ? { authorization: `Bearer ${idToken}` } : {}) },
    body: JSON.stringify({ data: {} }),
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
