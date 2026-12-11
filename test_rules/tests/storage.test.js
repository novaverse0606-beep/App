import { describe, it, before, after } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc } from 'firebase/firestore';
import { ref, uploadBytes, getBytes } from 'firebase/storage';
import { createEnv, seed } from './helpers.js';

let env;
const bytes = new Uint8Array([1, 2, 3]);
const storage = (uid) => env.authenticatedContext(uid).storage();

describe('storage', () => {
  before(async () => {
    env = await createEnv();
    await seed(env, async (db) => {
      await setDoc(doc(db, 'chats/c1'), { type: 'direct', members: ['ana', 'beto'], admins: [] });
      await setDoc(doc(db, 'chats/pub'), { type: 'channel', members: ['ana'], admins: ['ana'], isPublic: true });
      await setDoc(doc(db, 'chats/g1'), { type: 'group', members: ['ana', 'beto'], admins: ['ana'] });
    });
  });
  after(async () => { await env.cleanup(); });

  it('miembro sube nota de voz con metadatos propios', async () => {
    await assertSucceeds(uploadBytes(ref(storage('ana'), 'chats/c1/voice/a.m4a'), bytes,
      { contentType: 'audio/mp4', customMetadata: { uploaderUid: 'ana' } }));
    await assertSucceeds(getBytes(ref(storage('beto'), 'chats/c1/voice/a.m4a')));
  });

  it('rechaza no miembros, tipo incorrecto y suplantación', async () => {
    await assertFails(uploadBytes(ref(storage('carla'), 'chats/c1/voice/b.m4a'), bytes,
      { contentType: 'audio/mp4', customMetadata: { uploaderUid: 'carla' } }));
    await assertFails(uploadBytes(ref(storage('ana'), 'chats/c1/voice/c.m4a'), bytes,
      { contentType: 'image/png', customMetadata: { uploaderUid: 'ana' } }));
    await assertFails(uploadBytes(ref(storage('ana'), 'chats/c1/images/d.png'), bytes,
      { contentType: 'image/png', customMetadata: { uploaderUid: 'beto' } }));
    await assertFails(getBytes(ref(storage('carla'), 'chats/c1/voice/a.m4a')));
  });

  it('avatar solo en la carpeta propia', async () => {
    await assertSucceeds(uploadBytes(ref(storage('ana'), 'users/ana/avatar/p.jpg'), bytes, { contentType: 'image/jpeg' }));
    await assertFails(uploadBytes(ref(storage('ana'), 'users/beto/avatar/p.jpg'), bytes, { contentType: 'image/jpeg' }));
  });

  it('adjuntos de canal público legibles sin ser miembro', async () => {
    await assertSucceeds(uploadBytes(ref(storage('ana'), 'chats/pub/images/i.png'), bytes,
      { contentType: 'image/png', customMetadata: { uploaderUid: 'ana' } }));
    await assertSucceeds(getBytes(ref(storage('carla'), 'chats/pub/images/i.png')));
  });

  it('foto de grupo solo por administradores', async () => {
    await assertSucceeds(uploadBytes(ref(storage('ana'), 'groups/g1/photo/p.jpg'), bytes, { contentType: 'image/jpeg' }));
    await assertFails(uploadBytes(ref(storage('beto'), 'groups/g1/photo/p.jpg'), bytes, { contentType: 'image/jpeg' }));
  });

  it('historias en la carpeta propia y solo imágenes', async () => {
    await assertSucceeds(uploadBytes(ref(storage('ana'), 'stories/ana/s.jpg'), bytes, { contentType: 'image/jpeg' }));
    await assertFails(uploadBytes(ref(storage('ana'), 'stories/beto/s.jpg'), bytes, { contentType: 'image/jpeg' }));
    await assertFails(uploadBytes(ref(storage('ana'), 'stories/ana/s.txt'), bytes, { contentType: 'text/plain' }));
  });
});
