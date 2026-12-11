import { describe, it, before, after, beforeEach } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, writeBatch, serverTimestamp,
  collection, query, where, arrayUnion, Timestamp,
} from 'firebase/firestore';
import { createEnv, seed } from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid).firestore();

describe('historias', () => {
  before(async () => { env = await createEnv(); });
  beforeEach(async () => { await env.clearFirestore(); });

  const story = (extra) => ({
    authorId: 'ana', type: 'text', mediaUrl: null, text: 'Hola', background: 0xff111111,
    audience: 'contacts', viewerIds: ['beto'], createdAt: serverTimestamp(),
    expiresAt: Timestamp.fromMillis(Date.now() + 24 * 3600 * 1000), ...extra,
  });

  it('publica y solo la ve su audiencia', async () => {
    await assertSucceeds(setDoc(doc(db('ana'), 'stories/s1'), story()));
    await assertSucceeds(getDoc(doc(db('beto'), 'stories/s1')));
    await assertFails(getDoc(doc(db('carla'), 'stories/s1')));
    await assertSucceeds(getDocs(query(collection(db('beto'), 'stories'), where('viewerIds', 'array-contains', 'beto'))));
  });

  it('rechaza historias de otro autor o de más de 24 h', async () => {
    await assertFails(setDoc(doc(db('beto'), 'stories/s2'), story()));
    await assertFails(setDoc(doc(db('ana'), 'stories/s3'),
      story({ expiresAt: Timestamp.fromMillis(Date.now() + 48 * 3600 * 1000) })));
  });

  it('registra visualización y reacción', async () => {
    await setDoc(doc(db('ana'), 'stories/s1'), story());
    await assertSucceeds(setDoc(doc(db('beto'), 'stories/s1/viewers/beto'), { viewedAt: serverTimestamp(), reaction: '❤️' }));
    await assertFails(setDoc(doc(db('carla'), 'stories/s1/viewers/carla'), { viewedAt: serverTimestamp() }));
    await assertFails(setDoc(doc(db('beto'), 'stories/s1/viewers/carla'), { viewedAt: serverTimestamp() }));
    await assertSucceeds(getDoc(doc(db('ana'), 'stories/s1/viewers/beto')));
  });

  it('historias con foto: la ruta del archivo debe ser del autor', async () => {
    const img = (path) => story({ type: 'image', text: null, mediaUrl: 'https://x/y', mediaPath: path });
    await assertSucceeds(setDoc(doc(db('ana'), 'stories/f1'), img('stories/ana/f1.jpg')));
    await assertFails(setDoc(doc(db('ana'), 'stories/f2'), img('stories/beto/f2.jpg')));
    await assertFails(setDoc(doc(db('ana'), 'stories/f3'), story({ type: 'text', text: '' })));
  });

  it('el autor no figura en su audiencia ni cuenta como espectador', async () => {
    await assertFails(setDoc(doc(db('ana'), 'stories/s4'), story({ viewerIds: ['ana', 'beto'] })));
    await setDoc(doc(db('ana'), 'stories/s1'), story());
    await assertFails(setDoc(doc(db('ana'), 'stories/s1/viewers/ana'), { viewedAt: serverTimestamp() }));
  });

  it('las públicas se leen desde el perfil del autor', async () => {
    await setDoc(doc(db('ana'), 'stories/p1'), story({ audience: 'everyone' }));
    await assertSucceeds(getDocs(query(collection(db('carla'), 'stories'),
      where('authorId', '==', 'ana'), where('audience', '==', 'everyone'))));
    await assertFails(getDocs(query(collection(db('carla'), 'stories'), where('authorId', '==', 'ana'))));
  });

  after(async () => { await env.cleanup(); });
});
