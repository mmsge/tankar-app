# tankar

Tankar is a quick idea capture service: a home-screen PWA with one text field,
an offline queue, and a server that stores captures to SQLite and to markdown
files on disk.

## Read these first

Two documents govern this repository. They are committed here rather than passed
as chat attachments so they survive session boundaries, and they are re-readable
by any agent picking the project up.

| Document | What it is |
|---|---|
| [`docs/tankar-pilot-spec.md`](docs/tankar-pilot-spec.md) | The specification, and the source of truth |
| [`docs/tankar-agent-handoff.md`](docs/tankar-agent-handoff.md) | How the project is run, the PR breakdown, the rules |

Where the handoff and the spec disagree, ask rather than choose.

## Project rules

These hold in every session. A rule that lives only in a prompt is a rule that is
forgotten by session two.

- **Never commit to `hovud`.** Branch first, always. Conventional Commits,
  GPG-signed, squash-only merges. Use the shipped PR templates in `.github/`.
- **The Compose pin is `name: tankar`, the slug.** Not `tankar-app`, which is the
  repository. Not `/srv/tankar`, which is the checkout path. All three are
  deliberately different strings and none of them is a synonym for the others.
  `service_status` maps the container back to the service through that pin, so
  pinning anything else leaves Tankar showing as an orphan in `audit_box`.
- **Interface strings in Nynorsk.** Code, comments, commit messages, and docs in
  English.
- **No em dashes in prose written for this repository.** Commas and full stops.
  Text inherited verbatim from the box skeleton is left as it is, so this repo
  stays diffable against the skeleton and against every other service.
- **Do not deploy. Do not SSH to the box. Do not modify `mmsge/naustet-server`.**
  Markus does those. Stop at a merged PR and say what the deploy step would be.
  Changes to central ingress, routing, or the domain go to that repo by pull
  request, never here.
- **Phase two, in spec section 10, is not to be built or anticipated.** RDF,
  Oxigraph, SKOS, speech transcription, triage states, deletion, vector
  similarity, ntfy, MCP, Syncthing. None of it, not even a placeholder table, an
  unused column, or an abstraction that anticipates it. If a design choice would
  be different in light of phase two, note it in a decision record and choose the
  simple option now.

The four non-negotiables from spec section 4. If a change would violate one,
stop and ask:

1. The save is confirmed to the user instantly, before any network call.
2. There is never an authentication prompt. Long-lived bearer token only.
3. Capture never blocks on enrichment or on any third party.
4. `raatekst` is never modified after write.

## Local loop

```sh
make check      # boot + assert the contract, no Docker needed (scripts/smoke.sh)
make verify     # page dates + build + boot + healthz (needs Docker and the box network)
make logs       # follow logs
make status     # container status
```

`make verify` is the real loop and is what must pass before a PR merges. It dials
`172.18.0.1:4024`, the box's bridge gateway, so it only runs where Docker and
that interface exist. `make check` asserts the same behaviour without Docker and
is what CI runs.

<!-- Deployment & box context — KEEP this block. It is what a single-repo agent
     needs to work on this service safely without seeing the rest of the box. -->

## Deployment (Hetzner box)

| Key | Value |
|-----|-------|
| Slug / dir | `tankar` → `/srv/tankar` |
| Repository | `mmsge/tankar-app` |
| Domain | `tankar.msge.no` |
| Host port | `4024` (bound `172.18.0.1:4024`) |
| Runtime | Docker Compose |
| Deploy | `cd /srv/tankar && make deploy` |

**Central ingress — do NOT manage TLS/routing here.** Caddy (TLS + reverse proxy
for every domain) is central in **`github.com/mmsge/naustet-server`**. Do not add a
Caddy service to this repo. To change routing or the domain, edit that repo.

**Conventions this repo must follow:**
- Lives at `/srv/tankar`; the Compose project name is pinned (`name: tankar`) so a
  directory rename can never orphan named volumes.
- Publish the port on `172.18.0.1:4024` or `0.0.0.0:4024` — never `127.0.0.1`
  (central Caddy dials it at `172.18.0.1:4024`).
- Set `mem_limit` (the box is 3.7 GB / 2 vCPU) and don't run heavy builds on it.
- Expose an unauthenticated `GET /healthz` (returns `200 ok`) **and** keep the
  Compose `healthcheck:` that probes it. Without the healthcheck block the
  container reports no health status to `box_health`.
- Serve `robots.txt` + `sitemap.xml` at the root (absolute URLs, correct
  content-types, COPY'd into the image), plus as much structured/interop metadata
  as fits (schema.org JSON-LD, Open Graph, feeds, manifest, `llms.txt`, …). See
  `naustet-server/NEW-SERVICE.md` → "Web standards & discoverability".
- Every HTML page carries **git-derived creation/modification metadata** (the
  `meta name="date"`/`last-modified` pair, `article:published_time`/
  `article:modified_time`, JSON-LD `dateCreated`/`datePublished`/`dateModified`;
  `<lastmod>` in the sitemap). `scripts/generate-page-dates.sh` derives it on the
  checkout at `make deploy` (the image has no `.git`) into the gitignored
  `page-dates.json`; the app falls back to boot time when it's absent. Ships wired
  in this skeleton — keep it when replacing the starter server. HTTP
  `Last-Modified` (+ 304) only while the page stays static, never on
  DB/live-data-driven pages. See naustet-server ADR 0015 / msge-no ADR 0004.
  **The timestamps carry a local UTC offset and must be normalised before any
  HTTP-date is rendered.** See `docs/decision-records/0001-*`.

**Live data & full picture:** the box exposes a **Hetzner MCP at
`https://mcp.msge.no/mcp`** (OAuth). Call `get_service("tankar")`,
`list_services`, `next_free_port`, `port_map`, `conventions`, or `scaffold_service`
for authoritative, live answers. The static reference lives in `mmsge/naustet-server`
(`Caddyfile` = the port map; `services/tankar-msge-no.md` = this service's doc).

## Decision records

Non-obvious knowledge — an incident whose root cause is hard to re-derive, or a
deliberate choice between real alternatives — lives in `docs/decision-records/` as
append-only ADRs (`NNNN-short-slug.md`; update the README index). This is the same
practice used across every service on the box. **Create one when:**

- **An incident** occurs whose cause is a footgun someone could reintroduce —
  record the symptom, the trap, and the fix.
- **A specific decision** is made — a convention or config trade-off, why X instead
  of the obvious Y.

Skip routine changes with no trap and no alternative worth remembering. Records are
immutable once accepted; to change one, add a new record and mark the old
`Superseded by NNNN`. The **Contributors** field must make clear whether Markus was
*asked and answered* (name him only then) or an **agent decided on its own** (name
the agent). Add an optional `**Topics:**` line (comma-separated tags) so the record
surfaces in the pooled cross-service view at `adr.msge.no`. Decisions about central
ingress/routing/the box go in `naustet-server`; decisions about this service go
here. See `docs/decision-records/README.md`.
