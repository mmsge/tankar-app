# Tankar

Quick idea capture. A home-screen PWA with a single text field, an offline queue
that survives a train tunnel, and a server that stores every capture to SQLite
and to a markdown file on disk.

Obsidian is where writing lives, but it is a poor capture surface: cold start is
slow enough that an idea can evaporate, and choosing a filename and a folder adds
friction at the moment friction is most expensive. Tankar solves the capture half
only. Retrieval is deliberately minimal.

Slug `tankar`, repository `mmsge/tankar-app`, deployed to `/srv/tankar` and served
at `tankar.msge.no`. Those three strings are deliberately different.

## Documents

- [`docs/tankar-pilot-spec.md`](docs/tankar-pilot-spec.md) is the specification and
  the source of truth.
- [`docs/tankar-agent-handoff.md`](docs/tankar-agent-handoff.md) covers how the
  project is run, the PR breakdown, and the rules.
- [`CLAUDE.md`](CLAUDE.md) carries the standing rules and the box deployment context.
- [`docs/decision-records/`](docs/decision-records/) holds the append-only ADRs.

## Status

Pilot, built in seven PRs. This is PR 1, the foundation: the Python and FastAPI
scaffold, the discoverability files, and the page-dates plumbing. The capture
endpoint arrives in PR 2 and the installable PWA in PR 3, which is when the
14-day pilot clock starts.

The pilot is judged on one test: 20 captures in 14 days, of which at least 5 were
made somewhere Obsidian would not have been opened. It is allowed to fail.

## Local

```sh
make check      # boot + assert the contract, no Docker needed
make verify     # page dates + build + boot + healthz (needs Docker and the box network)
make logs       # follow logs
make status     # container status
```

`make verify` builds the image and dials `172.18.0.1:4024`, the box's bridge
gateway, so it only runs where Docker and that interface exist. `make check`
(`scripts/smoke.sh`) asserts the same contract with a plain `uvicorn` boot, and is
what CI runs on every pull request.

To run the app directly:

```sh
pip install -r requirements.txt
./scripts/generate-page-dates.sh
uvicorn server:app --reload --port 8080
```

## Deployment

A service on the shared Hetzner box (`msge`). Central TLS and routing live in
[`mmsge/naustet-server`](https://github.com/mmsge/naustet-server), never here. See
`CLAUDE.md` for the full deployment context, and ask the box MCP
(`get_service("tankar")`, `conventions()`) for authoritative live answers.

Registration and deploy are done by Markus, not by an agent:

```sh
ssh msge 'cd /root/naustet-server && make add-subdomain SUBDOMAIN=tankar DOMAIN=msge.no PORT=4024'
ssh msge 'git clone git@github.com:mmsge/tankar-app.git /srv/tankar'
ssh msge 'cd /srv/tankar && make deploy'
```

## Discoverability

`robots.txt` and `sitemap.xml` are served at the root, `COPY`d into the image, and
reachable even once the app is gated. Tankar is a private tool, so `robots.txt`
disallows the whole origin and the sitemap lists the origin root only.

## Page dates (creation/modification metadata)

Every site on the box carries git-derived created/modified timestamps
(naustet-server ADR 0015 / msge-no ADR 0004), and this repo ships the pattern
wired end to end:

- `scripts/generate-page-dates.sh` (pure git + POSIX sh) derives **created**
  (oldest commit author date) and **modified** (newest) into the gitignored
  `page-dates.json`. It runs on the **checkout**, because the image has no `.git`
  and the box has no Python outside containers. The Dockerfile `COPY`s the file
  in through an optional glob, so a bare `docker build` still works with a
  boot-time fallback.
- `server.py` stamps the dates into the page's `<meta name="date">` and
  `last-modified` pair, `article:published_time` and `article:modified_time`, and
  the JSON-LD `WebSite` node, and serves a truthful `Last-Modified` header with a
  304 on revalidation. **Drop the header once the page renders DB or live data**,
  because a git validator would let caches revalidate stale content. Keep the
  meta and JSON-LD.
- CI checks out with `fetch-depth: 0`, because a shallow clone collapses both
  dates onto the newest commit.

Site-level granularity, one created/modified pair, is correct here. The pages do
not have distinct histories.

The timestamps carry the committer's local UTC offset, which has to be normalised
before rendering an HTTP-date. See
[`docs/decision-records/0001-page-dates-utc-normalisation.md`](docs/decision-records/0001-page-dates-utc-normalisation.md).

## Pull requests

This repo ships the shared PR template set in `.github/`, copied from the box
skeleton so box-wide conventions are prompted at review time:

- `.github/pull_request_template.md`, the default used by the green **Create PR** button.
- `.github/PULL_REQUEST_TEMPLATE/{feature,fix,adr,chore}.md`, picked by appending
  `?template=NAME.md` to the compare URL, for example
  `.../compare/hovud...my-branch?expand=1&template=fix.md`.

Never commit to `hovud`. Conventional Commits, GPG-signed, squash-only merges.

## Licence

AGPL-3.0 (`SPDX-License-Identifier: AGPL-3.0-or-later`), see `LICENSE`. Keep the
`NOTICE`, which carries the AI-authorship disclosure. Built with AI,
[Laga med KI](https://msge.no/ki). Box-wide policy:
`naustet-server/docs/licensing/` and ADR 0018.
