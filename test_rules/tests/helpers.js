import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');

export async function createEnv() {
  return initializeTestEnvironment({
    projectId: 'demo-zync',
    firestore: { rules: readFileSync(join(root, 'firestore.rules'), 'utf8'), host: '127.0.0.1', port: 8080 },
    storage: { rules: readFileSync(join(root, 'storage.rules'), 'utf8'), host: '127.0.0.1', port: 9199 },
    database: { rules: readFileSync(join(root, 'database.rules.json'), 'utf8'), host: '127.0.0.1', port: 9000 },
  });
}

/** Siembra datos sin pasar por las reglas. */
export async function seed(env, fn) {
  await env.withSecurityRulesDisabled(async (ctx) => fn(ctx.firestore()));
}
