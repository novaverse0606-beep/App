import { describe, it, before, after, beforeEach } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { createEnv } from './helpers.js';

let env;
const rtdb = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).database();
const now = { '.sv': 'timestamp' };

describe('Realtime Database', () => {
  before(async () => { env = await createEnv(); });
  after(async () => { await env.cleanup(); });
  beforeEach(async () => {
    await env.clearDatabase();
    // `chatMembers` lo mantiene la Function `onChatWritten`.
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.database().ref('chatMembers/c1').set({ ana: true, beto: true });
    });
  });

  it('presencia: cada uno solo su estado y con formato válido', async () => {
    await assertSucceeds(rtdb('ana').ref('status/ana').set({ state: 'online', lastChanged: now }));
    await assertFails(rtdb('ana').ref('status/beto').set({ state: 'online', lastChanged: now }));
    await assertFails(rtdb('ana').ref('status/ana').set({ state: 'ocupada', lastChanged: now }));
    await assertFails(rtdb('beto').ref('status/ana').get());
  });

  it('escribiendo: solo miembros leen y cada uno escribe su marca', async () => {
    await assertSucceeds(rtdb('ana').ref('typing/c1/ana').set(now));
    await assertSucceeds(rtdb('beto').ref('typing/c1').get());
    await assertSucceeds(rtdb('ana').ref('typing/c1/ana').remove());

    await assertFails(rtdb('ana').ref('typing/c1/beto').set(now), 'suplantar a otro');
    await assertFails(rtdb('carla').ref('typing/c1/carla').set(now), 'no miembro escribe');
    await assertFails(rtdb('carla').ref('typing/c1').get(), 'no miembro lee');
    await assertFails(rtdb(null).ref('typing/c1').get(), 'sin sesión');
    await assertFails(rtdb('ana').ref('typing/c1/ana').set('hola'), 'no es una hora');
    await assertFails(rtdb('ana').ref('typing/c1/ana').set(Date.now() + 3_600_000), 'hora futura');
  });

  it('la lista de miembros no la toca ningún cliente', async () => {
    await assertFails(rtdb('carla').ref('chatMembers/c1/carla').set(true));
    await assertFails(rtdb('ana').ref('chatMembers/c1').get());
  });
});
