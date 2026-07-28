# Handoff: build Tankar

**How to use this document.** Commit it and `tankar-pilot-spec.md` to `docs/` on
`hovud` before starting any agent session. Both are repository files, not chat
attachments, so they survive context compaction and session boundaries. Add the
durable rules to `CLAUDE.md` per the section at the end, then open each session
with a short message pointing here.

Suggested opening message, in full:

> Read `docs/tankar-agent-handoff.md` and the spec it references. You are picking
> up at PR *n*. Reply with your read and any objections before writing code.

---

You are building **Tankar**, a quick idea capture service. Read
`docs/tankar-pilot-spec.md` in full before writing anything. It is the source of
truth. Where this document and the spec disagree, ask rather than choose.

## Bootstrap

The repository is `mmsge/tankar-app` on GitHub, default branch `hovud`. The slug
is `tankar`, the domain will be `tankar.msge.no`, and the checkout on the box
will be `/srv/tankar`. Repo name, slug, and path deliberately differ. Do not
assume they are the same string anywhere.

**Current state:** one commit containing the raw Naustet box skeleton, in its
**Node** variant, with the scaffold substitution never run. The README still
reads `# SLUG` and the docs still contain `__SLUG__` and `__PORT__`.

**The service is to be Python and FastAPI, not Node.** You are re-scaffolding,
not building on `server.js`.

If you have the Naustet Box MCP, call `conventions()` and
`scaffold_service("tankar", language="python", port=4024)` and use the returned
files. If you do not have that MCP, say so and stop; do not invent a project
structure.

Port 4024 is already allocated. Do not pick a different one.

Two things the skeleton is missing that the box conventions require, confirmed
absent rather than merely unseen. Write them yourself:

- `robots.txt`, containing `User-agent: *` and `Disallow: /`, since the service
  is gated
- `sitemap.xml`

Both must be `COPY`ed into the image and must return 200 even when the app is
gated. A selective Dockerfile that omits them ships 404s and fails the box audit.

The skeleton's README also links to `mmsge/hetzner-server` as the central
routing repository. That is stale. The correct name is `mmsge/naustet-server`.
Fix the reference in this repo and note it; do not touch the central repo.

## Ground rules

- Never commit to `hovud`. Branch first, always.
- Conventional Commits. Squash-only merges.
- Use the shipped PR templates. Append `?template=feature.md`, `fix.md`,
  `adr.md`, or `chore.md` to the compare URL as appropriate.
- `make verify` is the local loop: page dates, build, boot, healthz. It must pass
  before any PR is opened.
- CI checks out with `fetch-depth: 0`. Do not shallow it, or both page dates
  collapse onto the newest commit.
- Work locally with `git` and `gh`. Reach for MCP only for what cannot be
  verified locally, which here means box telemetry and conventions.
- Interface strings in Nynorsk. Code, comments, commit messages, and docs in
  English.
- No em dashes in any prose you write. Commas and full stops instead.
- Do not deploy. Do not SSH to the box. Do not modify `naustet-server`. Stop at
  a merged PR and say what the deploy step would be.

## Deliver as seven PRs, in order

Each must be independently reviewable and leave `hovud` deployable. The order
puts the installable app before persistent storage on purpose. The pilot measures
whether Markus captures more, and that clock cannot start until the icon is on
his phone.

1. **Foundation.** Replace the Node skeleton with the Python one. Run the
   `__SLUG__` and `__PORT__` substitution across all files including the PR
   templates. Fill `<PROJECT>` and `<YEAR>` in `NOTICE`, keeping the
   AI-authorship disclosure. Pin `name: tankar` in `docker-compose.yml`, the
   slug and not the repo name, or `service_status` will not find the container.
   Set `mem_limit: 256m`. Publish on `172.18.0.1:4024`. Author `robots.txt` and
   `sitemap.xml`. Port the git-derived page-dates stamping from `server.js` into
   the FastAPI app, keeping site-level granularity and the CI assertion. Add the
   `CLAUDE.md` rules below. Commit both docs to `docs/`. `make verify` must pass.
2. **Endpoint.** `POST /api/tankar` and `/healthz`. Accepts a client-generated
   ULID, raw text, and capture timestamp; returns an acknowledgement. Storage is
   a **throwaway JSONL append**, roughly twenty lines. Idempotent on the ULID,
   because the offline queue will replay. Do not build the SQLite schema here and
   do not abstract the storage behind an interface; it is being replaced, and a
   premature abstraction costs more than the rewrite.
3. **PWA shell.** Manifest, icons, autofocused textarea, send. Installable to an
   Android home screen. No framework. Markus starts using it after this merges,
   so treat it as production from here on.
4. **Offline queue.** Service worker plus IndexedDB. Writes confirm locally
   before the network is touched. Queue clears only on server acknowledgement,
   never on failure. This is the highest-risk component; test it in aeroplane
   mode and describe how you verified it.
5. **Real storage.** SQLite schema per spec section 6, markdown file writer, FTS5
   table. Swap it in behind the unchanged endpoint contract. **Migrate the JSONL
   captures rather than discarding them**, then delete the file. Real ideas will
   be in there by now, and losing them would undermine the pilot at the point
   trust is forming. Tests for the ULID replay case specifically.
6. **List page.** Reverse chronological, running total, FTS5 search box. The
   total goes here only, not on the capture screen.
7. **Enrichment.** Background task via Mistral, writes title and tags to the
   nullable columns only. Must not be able to fail the capture path.

PRs 1 to 3 are the critical path. Everything after them lands while Markus is
already capturing, so from PR 4 onwards a regression on the write path is a live
incident rather than a bug. PR 7 is additive and touches nothing on that path.

## What not to build

The spec's section 10 lists deferred work: RDF, Oxigraph, SKOS, speech
transcription, triage states, deletion, vector similarity, ntfy, MCP,
Syncthing. **None of it, not even a placeholder table, an unused column, or an
abstraction that anticipates it.** If a design choice would be different in
light of phase two, note it in a decision record and choose the simple option
now.

## Non-negotiables

From spec section 4. If a change would violate one of these, stop and ask.

- The save is confirmed to the user instantly, before any network call.
- There is never an authentication prompt. Long-lived bearer token only.
- Capture never blocks on enrichment or on any third party.
- `raatekst` is never modified after write.

## Decision records

Write records in `docs/decision-records/` for the two decisions the spec already
flags: client-generated ULIDs, and bearer token rather than sessions. Add others
only for genuine choices between real alternatives, not routine work. In
Contributors, name yourself as the deciding agent where Markus was not asked.
Include a `**Topics:**` line.

## Session structure

One session per PR. Do not attempt several in one context. By the fourth PR a
single long session is reasoning from a compacted summary of its own earlier
decisions, which is exactly where quality drops and where speculative
abstractions for phase two start creeping in.

The repository is the memory between sessions. At the end of each, make sure
anything a successor needs is in a decision record, the README, or `CLAUDE.md`,
not only in the conversation.

## First response

Do not start coding. Reply with your read of the spec, anything ambiguous or
underspecified, and anything you think is wrong. The spec was written before
either author had seen the skeleton, so expect friction at the edges, and
surface it rather than resolving it silently.

## Rules for `CLAUDE.md`

The skeleton ships a `CLAUDE.md`. Add the following to it in PR 1, since these
must hold in every session and a rule that lives only in a prompt is a rule that
is forgotten by session two.

- Point to `docs/tankar-pilot-spec.md` and `docs/tankar-agent-handoff.md` at the
  top, so a fresh session orients itself without being told.
- Never commit to `hovud`.
- The compose pin is `name: tankar`, the slug. Not `tankar-app`, which is the
  repository, and not `/srv/tankar`, which is the path.
- Interface strings in Nynorsk. Code, comments, commits, and docs in English.
- No em dashes in prose. Commas and full stops.
- Do not deploy, do not SSH to the box, do not modify `mmsge/naustet-server`.
- Phase two, in spec section 10, is not to be built or anticipated.

---

## Notes for Markus, not for the agent

**Two of these are skeleton bugs, not Tankar bugs.** The missing `robots.txt`
and `sitemap.xml`, and the stale `mmsge/hetzner-server` reference in the README,
affect every service scaffolded from the template. The agent will patch them
locally in `tankar-app`, which is right for unblocking the build, but the real
fix belongs upstream in the skeleton. Worth an issue while it is fresh, because
the conventions and the onboarding steps both currently claim those two files
ship when they do not, which means anything relying on that claim is wrong for
every future service too.

**Do the box registration yourself**, after PR 1 merges. The agent has read-only
box access and no SSH, which is the right arrangement:

```sh
ssh msge 'cd /root/hetzner-server && make add-subdomain SUBDOMAIN=tankar DOMAIN=msge.no PORT=4024'
ssh msge 'git clone git@github.com:mmsge/tankar.git /srv/tankar'
ssh msge 'cd /srv/tankar && make deploy'
```

Then verify `curl -sI https://tankar.msge.no`, plus `/robots.txt` and
`/sitemap.xml` both returning 200, and fill in
`naustet-server/services/tankar-msge-no.md`.

**Deploy after PR 3, not at the end.** You need the PWA on your phone's home
screen early, because the only question the pilot answers is behavioural and the
14 days do not start until you can actually capture. PRs 4 to 6 can land under
you while you are already using it.

**Watch for gold-plating at PR 4.** The offline queue is where a capable agent
will want to build a sync engine. It needs to move rows out of IndexedDB and
nothing more.
