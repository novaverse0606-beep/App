import { describe, it, before, after, beforeEach } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp, deleteField } from 'firebase/firestore';
import { createEnv, seed } from './helpers.js';

let env;
const profile = (username, extra = {}) => ({
  username, displayName: 'Ana', bio: '', photoUrl: null,
  createdAt: serverTimestamp(), searchKeys: ['a', 'an', 'ana'], ...extra,
});

async function register(db, uid, username, extra) {
  const b = writeBatch(db);
  b.set(doc(db, 'users', uid), profile(username, extra));
  b.set(doc(db, 'usernames', username), { uid });
  return b.commit();
}

describe('usuarios y usernames', () => {
  before(async () => { env = await createEnv(); });
  after(async () => { await env.cleanup(); });
  beforeEach(async () => { await env.clearFirestore(); });

  it('crea perfil y reserva username en una transacción', async () => {
    const db = env.authenticatedContext('ana').firestore();
    await assertSucceeds(register(db, 'ana', 'ana_99'));
  });

  it('rechaza un username ya reservado por otra persona', async () => {
    await seed(env, (db) => setDoc(doc(db, 'usernames', 'ana_99'), { uid: 'otro' }));
    const db = env.authenticatedContext('ana').firestore();
    await assertFails(register(db, 'ana', 'ana_99'));
  });

  it('rechaza perfil sin reserva de username', async () => {
    const db = env.authenticatedContext('ana').firestore();
    await assertFails(setDoc(doc(db, 'users', 'ana'), profile('ana_99')));
  });

  it('rechaza username con formato inválido', async () => {
    const db = env.authenticatedContext('ana').firestore();
    await assertFails(register(db, 'ana', 'Ana Mayús'));
  });

  it('no permite crear el perfil de otro usuario', async () => {
    const db = env.authenticatedContext('ana').firestore();
    await assertFails(register(db, 'beto', 'beto'));
  });

  it('no permite usuarios sin sesión', async () => {
    const db = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, 'users', 'ana')));
  });

  it('edita bio pero no createdAt', async () => {
    const db = env.authenticatedContext('ana').firestore();
    await register(db, 'ana', 'ana_99');
    await assertSucceeds(updateDoc(doc(db, 'users', 'ana'), { bio: 'Hola' }));
    await assertFails(updateDoc(doc(db, 'users', 'ana'), { createdAt: new Date(0) }));
    await assertFails(updateDoc(doc(db, 'users', 'ana'), { bio: 'x'.repeat(161) }));
  });

  it('cambia de username liberando el anterior', async () => {
    const db = env.authenticatedContext('ana').firestore();
    await register(db, 'ana', 'ana_99');
    const b = writeBatch(db);
    b.update(doc(db, 'users', 'ana'), { username: 'ana_nueva' });
    b.set(doc(db, 'usernames', 'ana_nueva'), { uid: 'ana' });
    b.delete(doc(db, 'usernames', 'ana_99'));
    await assertSucceeds(b.commit());
  });

  it('no puede borrar la reserva de otro', async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'users', 'beto'), { username: 'beto' });
      await setDoc(doc(db, 'usernames', 'beto'), { uid: 'beto' });
    });
    const db = env.authenticatedContext('ana').firestore();
    await assertFails(writeBatch(db).delete(doc(db, 'usernames', 'beto')).commit());
  });

  it('ajustes privados solo para el dueño', async () => {
    const ana = env.authenticatedContext('ana').firestore();
    const beto = env.authenticatedContext('beto').firestore();
    await assertSucceeds(setDoc(doc(ana, 'users/ana/private/settings'), { privacy: { lastSeen: 'nobody' } }));
    await assertFails(setDoc(doc(ana, 'users/ana/private/settings'), { privacy: { lastSeen: 'contacts' } }));
    await assertFails(setDoc(doc(ana, 'users/ana/private/settings'), { otro: true }));
    await assertFails(setDoc(doc(ana, 'users/ana/private/presence'), { state: 'online' }));
    await assertFails(getDoc(doc(beto, 'users/ana/private/settings')));
    await assertFails(setDoc(doc(beto, 'users/ana/private/settings'), { privacy: {} }));
  });

  it('ajustes de notificaciones validados', async () => {
    const ana = env.authenticatedContext('ana').firestore();
    const ok = { messages: true, groups: false, activity: true, preview: false };
    await assertSucceeds(setDoc(doc(ana, 'users/ana/private/settings'), { notifications: ok }));
    await assertFails(setDoc(doc(ana, 'users/ana/private/settings'), { notifications: { ...ok, preview: 'no' } }));
    await assertFails(setDoc(doc(ana, 'users/ana/private/settings'), { notifications: { ...ok, spam: true } }));
  });

  it('dispositivos: solo el dueño, con FID', async () => {
    const ana = env.authenticatedContext('ana').firestore();
    const beto = env.authenticatedContext('beto').firestore();
    const device = { platform: 'android', model: 'Android 15', fid: 'fid-abc', appVersion: '0.1.0+1',
      createdAt: serverTimestamp(), lastActiveAt: serverTimestamp() };
    await assertSucceeds(setDoc(doc(ana, 'users/ana/devices/d1'), device));
    await assertSucceeds(updateDoc(doc(ana, 'users/ana/devices/d1'), { fid: 'fid-new', lastActiveAt: serverTimestamp() }));
    await assertFails(setDoc(doc(ana, 'users/ana/devices/d2'), { ...device, fid: '' }));
    await assertFails(setDoc(doc(ana, 'users/ana/devices/d3'), { ...device, fcmToken: 'x' }));
    await assertFails(setDoc(doc(beto, 'users/ana/devices/d4'), device));
    await assertFails(getDoc(doc(beto, 'users/ana/devices/d1')));
  });

  it('ajustes de IA validados', async () => {
    const ana = env.authenticatedContext('ana').firestore();
    const ok = { enabled: true, learningEnabled: false, transcriptionEnabled: false,
      authorizedChatIds: [], includeOthersMessages: false, updatedAt: serverTimestamp() };
    await assertSucceeds(setDoc(doc(ana, 'users/ana/private/ai'), ok));
    await assertFails(setDoc(doc(ana, 'users/ana/private/ai'), { ...ok, enabled: 'si' }));
    await assertFails(setDoc(doc(ana, 'users/ana/private/otro'), { x: 1 }));
  });

  it('presencia es de solo lectura para clientes', async () => {
    const ana = env.authenticatedContext('ana').firestore();
    await assertSucceeds(getDoc(doc(ana, 'presence/beto')));
    await assertFails(setDoc(doc(ana, 'presence/ana'), { online: true }));
  });

  it('memoria de IA aislada por usuario', async () => {
    const ana = env.authenticatedContext('ana').firestore();
    const beto = env.authenticatedContext('beto').firestore();
    const entry = { text: 'Prefiere café', kind: 'preference', embedding: [0.1], source: null,
      createdAt: serverTimestamp(), lastUsedAt: null };
    // Solo las Functions crean recuerdos (con embeddings del servidor).
    await assertFails(setDoc(doc(ana, 'aiMemory/ana/entries/m1'), entry));
    await seed(env, (db) => setDoc(doc(db, 'aiMemory/ana/entries/m1'), entry));
    await assertSucceeds(getDoc(doc(ana, 'aiMemory/ana/entries/m1')));
    await assertFails(getDoc(doc(beto, 'aiMemory/ana/entries/m1')));
    await assertFails(updateDoc(doc(ana, 'aiMemory/ana/entries/m1'), { text: 'otro' }));
    await assertFails(deleteDoc(doc(beto, 'aiMemory/ana/entries/m1')));
    await assertSucceeds(deleteDoc(doc(ana, 'aiMemory/ana/entries/m1')));
    await assertFails(getDoc(doc(ana, 'aiState/ana')));
    await assertFails(getDoc(doc(ana, 'aiUsage/ana')));
  });

  it('actividad: el cliente no puede crear notificaciones', async () => {
    const ana = env.authenticatedContext('ana').firestore();
    await assertFails(setDoc(doc(ana, 'notifications/beto/items/n1'), { read: false }));
    await seed(env, (db) => setDoc(doc(db, 'notifications/ana/items/n1'), { read: false, type: 'reaction' }));
    await assertSucceeds(updateDoc(doc(ana, 'notifications/ana/items/n1'), { read: true }));
    await assertFails(updateDoc(doc(ana, 'notifications/ana/items/n1'), { type: deleteField() }));
    await assertFails(getDoc(doc(env.authenticatedContext('beto').firestore(), 'notifications/ana/items/n1')));
  });
});
