# sdmguild.com: receiving the SDM export (draft, not installed)

Nothing here has been added to the website. It's a starting point that matches the site's
current structure (static `public/`, Node functions in `api/`, no database, Vercel), to discuss
before anything is changed.

## What arrives

The SDM Uploader POSTs the addon's export to `/api/sdm-upload`:

- `Authorization: Bearer <SDM_UPLOAD_TOKEN>`: a new Vercel production secret, given to whoever runs the uploader
- body: JSON, format 1, about 50-500 KB for a guild of SDM's size

| Field | Contents |
|---|---|
| `guild`, `exportedAt`, `exportedBy`, `generator` | whose snapshot, and when |
| `members[]` | GUID, name, class, level, rank, main, last online; with SDM: talents per tree and spec, item level, gear item IDs, professions and recipe IDs, Liner Notes, play times |
| `recipeNames` | recipe ID to name |
| `events[]` | title, kind, start, slots, lineup by role, waitlist, maybe, attendance |
| `news[]` | dings, deaths, epics, first kills, milestones, joins, with plain text |
| `board[]` | officer posts |
| `recruits[]`, `recruiters[]` | the Fresh Monkey Board and recruiter stats |
| `fleaPoints` | standings and the ledger's entries |

`api/sdm-upload.js` checks the token (constant-time), the size (4 MB at most) and the shape, refuses
other guilds, and never lets an older snapshot replace a newer one. Its tests: `node --test`.

## To decide before installing it

1. **Where to keep the snapshot.** The site has no database. Options:
   - **Vercel Blob**: one JSON file, overwritten on each upload (`@vercel/blob`, a store linked to the project).
   - **Upstash Redis** from the Vercel Marketplace: one key.
   - Edge Config is meant for rarely changed settings, so it's a poor fit.
2. **What the public pages show.** The export holds things members shared with the guild (Liner
   Notes, play times, the officer board, Flea Points). Pick which of these the website may show
   publicly, or keep some behind a guild-only page.
3. **Where it shows up**: a new section on `/forever`, a new page, or both.
