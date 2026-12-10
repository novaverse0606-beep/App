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

  after(async () => { await env.cleanup(); });
});
