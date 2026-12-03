// DRAFT for sdmguild.com, not installed: receives the SDM addon's export from
// the SDM Uploader. See Website/README.md for the questions to settle first
// (where to store it, and what the public pages may show).
//
// POST /api/sdm-upload
//   Authorization: Bearer <SDM_UPLOAD_TOKEN>   (a Vercel production secret)
//   Content-Type: application/json             (the export, format 1)
// 200 { ok: true, exportedAt } | 400 | 401 | 405 | 409 | 413 | 503
import { timingSafeEqual } from 'node:crypto';

const MAX_BYTES = 4 * 1024 * 1024;
const GUILD = 'Sonic Death Monkey';

function sameToken(given, expected) {
  if (typeof given !== 'string' || typeof expected !== 'string' || expected.length < 24) return false;
  const a = Buffer.from(given);
  const b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
}

function fail(status, code, message, headers = {}) {
  return Response.json({ error: { code, message } }, { status, headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...headers } });
}

// The export's shape, checked before anything is stored.
export function checkExport(data) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) return 'not an object';
  if (data.format !== 1) return 'unknown format';
  if (data.guild !== GUILD) return 'another guild';
  if (!Number.isInteger(data.exportedAt)) return 'no export time';
  for (const key of ['members', 'events', 'news', 'board', 'recruits', 'recruiters']) {
    if (!Array.isArray(data[key])) return `missing ${key}`;
  }
  if (!data.fleaPoints || !Array.isArray(data.fleaPoints.standings)) return 'missing fleaPoints';
  return null;
}

// store: { latest(): Promise<{ exportedAt } | null>, save(data): Promise<void> }
export function createSdmUploadHandler({ store, token = process.env.SDM_UPLOAD_TOKEN } = {}) {
  return {
    async fetch(request) {
      if (request.method !== 'POST') return fail(405, 'METHOD_NOT_ALLOWED', 'Use POST.', { Allow: 'POST' });
      const auth = request.headers.get('authorization') ?? '';
      if (!sameToken(auth.replace(/^Bearer\s+/i, ''), token)) return fail(401, 'UNAUTHORIZED', 'Wrong upload token.');
      const length = Number(request.headers.get('content-length') ?? 0);
      if (length > MAX_BYTES) return fail(413, 'TOO_LARGE', 'The export is too large.');
      const text = await request.text();
      if (Buffer.byteLength(text) > MAX_BYTES) return fail(413, 'TOO_LARGE', 'The export is too large.');
      let data;
      try { data = JSON.parse(text); } catch { return fail(400, 'BAD_JSON', 'The export is not JSON.'); }
      const problem = checkExport(data);
      if (problem) return fail(400, 'BAD_EXPORT', `The export was refused: ${problem}.`);
      try {
        const latest = await store.latest();
        // an older snapshot (someone else logged out earlier) never replaces a newer one
        if (latest && latest.exportedAt > data.exportedAt) {
          return fail(409, 'OLDER_EXPORT', 'A newer snapshot is already stored.');
        }
        await store.save(data);
        return Response.json({ ok: true, exportedAt: data.exportedAt }, { headers: { 'Cache-Control': 'no-store' } });
      } catch (error) {
        console.error('SDM upload could not be stored', { message: error?.message });
        return fail(503, 'STORE_UNAVAILABLE', 'The snapshot could not be stored. Try again shortly.');
      }
    },
  };
}
