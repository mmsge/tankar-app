# Tankar: quick idea capture

**Pilot specification, v1**
Author: Markus, with Claude
Date: 27 July 2026
Status: ready to build

---

## 1. Problem

Obsidian is where writing lives, but it is a poor capture surface. Cold start on
Android is slow enough that an idea can evaporate before a note exists, and
deciding on a filename and a folder adds friction at the exact moment friction
is most expensive. Ideas that do get written are then hard to find again.

Tankar solves the capture half only. Retrieval is deliberately minimal in the
pilot.

## 2. Success criteria

The pilot runs for **14 days** and is judged on one test:

> **20 captures in 14 days, of which at least 5 were made somewhere Obsidian
> would not have been opened.**

The second clause is the real measure. Volume alone can be dutiful use of a new
toy at a desk. Captures made on a platform, in bed, or mid-walk are the
behaviour change being bought.

If the test fails, the deferred layers in section 10 are not built. The pilot is
allowed to fail, and a pilot that cannot fail is just permanent scaffolding.

## 3. Scope

**In scope**

- A home-screen PWA with a single text field
- Offline capture with a local queue that flushes when connectivity returns
- Server ingest to SQLite and to markdown files on disk
- Asynchronous enrichment producing a title and tags via a hosted LLM API
- A plain reverse-chronological list page with a running total

**Out of scope for the pilot**

- RDF or SKOS metadata layer
- Server-side speech transcription
- Tags applied at capture time
- Triage queue and workflow states
- Vector similarity and resurfacing notifications
- MCP server
- Syncthing propagation to the phone

These are parked, not cancelled. See section 10.

## 4. Non-negotiables

Capture habits rarely decay gradually. They die on a single bad experience: an
idea is typed, something fails, the idea is lost, and trust does not come back.
The following are requirements, not polish.

| Requirement | Rationale |
|---|---|
| Optimistic UI: confirm the save instantly, sync afterwards | Perceived speed is the product |
| No authentication prompt, ever | A login screen at capture time is fatal |
| Installed to the home screen, not a browser bookmark | Browser chrome costs seconds and a decision |
| Capture never blocks on enrichment | The write path must not depend on a third party being up |
| Visible running count on the list page | Cheapest available habit reinforcement |
| Interface language is Nynorsk | House convention |

## 5. Capture surface

A PWA served from `tankar.msge.no`, installed to the Android home screen.

**Interaction**

1. Tap the icon.
2. A textarea is focused on load, so the keyboard appears without a second tap.
3. Type, or tap the Gboard microphone and speak.
4. Tap send. The field clears immediately and a confirmation appears.

Target: under three seconds from pocket to typing.

**Voice**

Voice is handled entirely by Gboard's on-device dictation. No server
transcription in the pilot. This is on-device, offline, fast, and supports
Norwegian.

Two expected quirks, both acceptable:

- Output will be Bokmål-flavoured. Irrelevant for a note to self, and the
  enrichment pass writes the Nynorsk title and tags regardless.
- Output will be one long unpunctuated run-on. Fine for a quick idea.

The significant advantage over server-side transcription is that the transcript
lands in the textarea, so it is reviewed in the moment. A garbled transcript is
corrected on the spot rather than discovered months later.

The limitation is that this is not hands-free. It requires screen on, app open,
keyboard up. The walking-in-the-rain case is not solved in the pilot, and that
is an accepted trade.

**Offline behaviour**

A service worker plus an IndexedDB queue is mandatory, not an enhancement. A
significant share of captures will happen on trains with no signal.

- Writes go to IndexedDB first and are confirmed to the user immediately.
- A background sync flushes the queue to the server when connectivity returns.
- Queued items are visibly marked as pending in the list.
- The queue is never cleared on failure, only on confirmed server acknowledgement.

## 6. Data model

SQLite, single file, WAL mode.

```sql
CREATE TABLE tankar (
    id           TEXT PRIMARY KEY,      -- ULID, generated client-side
    raatekst     TEXT NOT NULL,         -- exactly what was typed or dictated
    skapt        TEXT NOT NULL,         -- ISO 8601, client-side capture time
    motteke      TEXT NOT NULL,         -- ISO 8601, server receipt time
    kjelde       TEXT NOT NULL,         -- 'pwa' | 'pwa-offline'
    fil          TEXT,                  -- path to the markdown file on disk
    tittel       TEXT,                  -- from enrichment, nullable
    merkelappar  TEXT,                  -- JSON array, from enrichment, nullable
    rikja        TEXT                   -- ISO 8601 enrichment timestamp, nullable
);

CREATE VIRTUAL TABLE tankar_fts USING fts5(
    raatekst, tittel, merkelappar,
    content='tankar', content_rowid='rowid'
);
```

Notes:

- The ID is generated **client-side** so that offline captures have a stable
  identity, and so a replayed queue is idempotent on the server.
- `skapt` is capture time, `motteke` is receipt time. For offline captures these
  differ, sometimes by hours. Capture time is what matters.
- `raatekst` is never modified. Enrichment only ever writes to the nullable
  columns.
- FTS5 is included in the pilot because it is a single table and costs nothing,
  even though search is barely used at twenty items.

**Markdown on disk**

Every idea is also written as a file: `/srv/tankar/data/tankar/YYYY/MM/{ulid}.md`,
with YAML frontmatter carrying the same fields.

**One file per idea. Never append to a shared inbox file.** Appending from two
devices is a conflict generator, and this also keeps the door open for Syncthing
propagation later without redesign.

The files make the system disposable in the good sense: if the service is
abandoned, the ideas remain as greppable, portable markdown.

## 7. Enrichment

Runs asynchronously after the capture is durably stored, as a FastAPI background
task. Never on the request path.

- Input: `raatekst`
- Output: a short Nynorsk title, and two to four Nynorsk tags
- Provider: a hosted API, so nothing is loaded into memory locally

**Tag drift is the main risk.** Free-form tagging produces two hundred
near-synonyms within a month. Mitigation for the pilot: pass the existing
distinct tag list into the prompt with an instruction to reuse an existing tag
unless the idea is genuinely new territory. At pilot volume this fits in the
prompt trivially. The structural fix, a SKOS vocabulary, is phase two.

Failure handling: on error, leave the columns null, log, and move on. A missing
title is a cosmetic problem. Enrichment must never be able to affect capture.

## 8. Retrieval

One page. Reverse chronological list of every idea, showing title where present
and the raw text where not, with the capture date and a running total at the
top.

A search box over FTS5 is included because it is nearly free, but it is not
expected to earn its keep at pilot volume.

No triage, no states, no editing, no deletion in the pilot UI. Deletion, when it
arrives, matters a great deal, but it is a phase two concern and inventing the
workflow before there is anything to triage is premature.

## 9. Deployment

Target: **naustet**, alongside existing services.

Measured constraints as of 27 July 2026:

- 3806 MB total RAM, 1669 MB available (43.9 per cent)
- 4096 MB swap, 1322 MB already in use (32.3 per cent)
- Load average 1.03 / 0.63 / 0.42
- 37 containers running, none unhealthy, no warnings

The box is healthy but full. The swap figure means the kernel has already
evicted over a gigabyte under pressure. This directly shapes the pilot: it fits
precisely because the three heavy components are absent. No local speech model,
no local embedding model, no triplestore.

**Requirements**

- Single container: FastAPI, uvicorn, SQLite. Expect 100 to 150 MB resident.
- Built from the box skeleton: `scaffold_service("tankar", language="python")`.
- Docker Compose, not Podman. The `name: tankar` project pin is what makes the
  container attributable to the slug for `service_status`. **Note the trap:** the
  repository is `tankar-app` and the checkout is `/srv/tankar`, but the pin must
  be the slug, `tankar`. Pinning it to the repo name leaves the service showing
  as an orphan container in `audit_box`.
- Host port **4024**, allocated by `next_free_port` and authoritative in the
  Caddyfile.
- Publish on `172.18.0.1:4024`. Never `127.0.0.1`. Central Caddy dials the
  service at the bridge gateway.
- `mem_limit: 256m`, explicitly set.
- No Caddy service in this repo. Routing is central, in `mmsge/naustet-server`.
- Expose `/healthz`.
- **`robots.txt` and `sitemap.xml` must be written by hand.** The box conventions
  require them and the onboarding steps claim the skeleton ships them, but it does
  not. `robots.txt` is `User-agent: * / Disallow: /`, since the service is gated.
  Both must be `COPY`ed into the image and reachable even when the app is gated,
  so a selective Dockerfile that omits them ships 404s.
- Git-derived page dates via `scripts/generate-page-dates.sh`, hooked into
  `make deploy`. Site-level granularity is correct here; the pages do not have
  distinct histories. Watch the two documented traps: a selective `COPY` that
  misses the generated JSON, and `pip install .` relocating the app so
  `__file__`-relative paths no longer find it.
- SQLite file and the markdown tree on a named volume, backed up with the rest.

**Access control**

The site must not be publicly writable, but must also never present a login
prompt at capture time. Approach: a long-lived bearer token embedded in the
installed PWA, checked by the service on write. Not strong security, and
appropriate to the threat model, which is drive-by bots rather than a targeted
adversary. Do not let this decision expand into a session system during the
pilot.

## 10. Phase two, parked

Listed so that they are visibly deferred rather than forgotten. None of these
are built before day 15, and none are built at all if the section 2 test fails.

**RDF and SKOS metadata layer.** SQLite remains the system of record; triples
are a derived projection into Oxigraph, rebuilt from SQLite on demand. Buys a
controlled vocabulary that solves tag drift structurally, cross-source linking
to trips, books, and scrobbles, and a query surface an LLM can hit without a
bespoke tool per question. Deliberately deferred because an ontology designed
against sixty real captured ideas will be materially better than one designed
against an imagined shape. Waiting improves it, not merely postpones it.

**Server-side speech transcription.** NB-Whisper for genuine hands-free capture.
Blocked on hardware: it will not fit on naustet and requires the second box from
the wider service reorganisation.

**Triage workflow.** States `ny → aktiv → arkivert`, with promote, merge, and
delete. Deletion is the important verb. A capture system without a discard
ritual becomes a landfill, and then it stops being opened.

**Vector similarity and resurfacing.** `sqlite-vec` for nearest neighbours, plus
an ntfy push twice a week carrying one stale idea and its neighbours.

**MCP server.** `search_tankar`, `get_stale`, and a SPARQL endpoint once the
graph exists, so a Claude conversation can pull the backlog in during planning.

**Syncthing propagation.** Markdown files reach the phone as a daemon, not as a
headless Electron process on a server. Obsidian mobile then opens the folder for
reading long-form. This was evaluated and rejected as an Obsidian-on-a-server
design; Syncthing achieves the same outcome at a fraction of the operational
cost and, unlike Obsidian, fails loudly.

## 11. Repository and conventions

- Repository `mmsge/tankar-app` on GitHub, pending the move to a European
  alternative. Slug `tankar`, checkout on the box at `/srv/tankar`, domain
  `tankar.msge.no`.
- Licence AGPL-3.0, `SPDX-License-Identifier: AGPL-3.0-or-later`. The `NOTICE`
  file carries the AI-authorship disclosure and must be kept, with `<PROJECT>`
  and `<YEAR>` filled in. Given how much of this codebase an agent will write,
  that file is substantive rather than boilerplate.
- Default branch `hovud`. Never commit directly to it.
- Conventional Commits, GPG-signed, squash-only merges.
- Interface strings in Nynorsk; code, comments, and this document in English.
- This specification and the agent handoff live in `docs/`, committed to the
  repository rather than passed as chat attachments, so they survive session
  boundaries and stay re-readable by any agent working on the project.
- Append-only decision records in `docs/decision-records/`, index kept current.
  Two are expected during the pilot, both being deliberate choices between real
  alternatives rather than routine changes:
  - Client-generated ULIDs, chosen so offline captures have stable identity and
    queue replay is idempotent.
  - A long-lived bearer token rather than sessions, chosen because a login
    prompt on the capture path is disqualifying.
  The Contributors field must state whether Markus was asked and answered, or
  whether an agent decided alone. Add a `**Topics:**` line so the records surface
  at `adr.msge.no`.

## 12. Open questions

1. Does Gboard dictation in practice feel fast enough, or does the keyboard step
   add enough friction to matter? Worth testing before the PWA is finished, since
   it is testable today with any text field.

**Resolved.** Enrichment uses Mistral. Cost is negligible at this volume on any
provider, so the choice rests on it being European and on its Nynorsk output
already being known quantity from Linjeskift. Verify current pricing and model
names at implementation time.

**Resolved.** The running total appears on the list page only. The capture screen
stays a textarea and a button.

---

## Build order

Ordered so that the icon reaches the home screen as early as possible. The pilot
measures a behaviour change, and the fourteen days cannot begin until capture is
physically possible.

1. Foundation: Python re-scaffold, substitution, licence, `robots.txt`,
   `sitemap.xml`, page-dates port
2. `POST /api/tankar` with a throwaway JSONL append as storage. Deploy to
   naustet behind Caddy and verify end to end
3. PWA shell: autofocused textarea, manifest, home-screen install. **The pilot
   clock starts here**
4. Service worker and IndexedDB queue, verified in aeroplane mode
5. Real storage: SQLite schema per section 6, markdown writer, one-off migration
   of everything captured in the interim
6. List page with running total, FTS5 search
7. Enrichment background task

**The seam that makes this work** is the API contract. `POST /api/tankar` accepts
a client-generated ULID, the raw text, and the capture timestamp, and returns an
acknowledgement, from step 2 onwards. Step 5 swaps the storage behind it without
touching the client.

The JSONL file is deliberately throwaway, perhaps twenty lines, and is deleted in
step 5. **Ideas captured before step 5 must be migrated, not discarded.** Losing
the first week of real captures would poison the pilot at precisely the point
where trust in the tool is being established.

Step 7 can land at any point during the fourteen days, because it touches nothing
on the capture path.
