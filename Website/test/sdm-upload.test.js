import test from 'node:test';
import assert from 'node:assert/strict';
import { createSdmUploadHandler } from '../api/sdm-upload.js';

const TOKEN = 'a-long-random-upload-token-123456';

function memoryStore() {
  let saved = null;
  return { latest: async () => saved, save: async (data) => { saved = data; }, get saved() { return saved; } };
}

function exportOf(exportedAt = 1796000000) {
  return { format: 1, guild: 'Sonic Death Monkey', exportedAt, members: [], events: [], news: [], board: [], recruits: [], recruiters: [], fleaPoints: { standings: [], entries: [] } };
}

function post(body, token = TOKEN) {
  return new Request('https://sdmguild.com/api/sdm-upload', {
    method: 'POST', headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
}

test('stores a valid export sent with the right token', async () => {
  const store = memoryStore();
  const handler = createSdmUploadHandler({ store, token: TOKEN });
  const response = await handler.fetch(post(exportOf()));
  assert.equal(response.status, 200);
  assert.equal(store.saved.exportedAt, 1796000000);
});

test('refuses a wrong token, another guild and a broken export', async () => {
  const store = memoryStore();
  const handler = createSdmUploadHandler({ store, token: TOKEN });
  assert.equal((await handler.fetch(post(exportOf(), 'wrong-token-wrong-token-wrong'))).status, 401);
  assert.equal((await handler.fetch(post({ ...exportOf(), guild: 'Other Guild' }))).status, 400);
  assert.equal((await handler.fetch(post({ format: 1 }))).status, 400);
  assert.equal(store.saved, null);
});

test('an older snapshot never replaces a newer one', async () => {
  const store = memoryStore();
  const handler = createSdmUploadHandler({ store, token: TOKEN });
  await handler.fetch(post(exportOf(200)));
  assert.equal((await handler.fetch(post(exportOf(100)))).status, 409);
  assert.equal(store.saved.exportedAt, 200);
});

test('only POST', async () => {
  const handler = createSdmUploadHandler({ store: memoryStore(), token: TOKEN });
  const response = await handler.fetch(new Request('https://sdmguild.com/api/sdm-upload'));
  assert.equal(response.status, 405);
});
