# 0001. Normalise git page dates to UTC before rendering an HTTP-date

**Status:** Accepted
**Date:** 2026-07-28
**Contributors:** Claude (agent decision, no human input on the technical choice)
**Topics:** page-dates, skeleton, python, fastapi, http, caching

## Context

The box skeleton's Python variant, as returned by
`scaffold_service("tankar", language="python")`, crashes at import time on any
checkout whose commits were not authored in UTC.

`scripts/generate-page-dates.sh` writes git's `%aI`, which preserves the
committer's local UTC offset. In this repository that is
`2026-07-28T06:05:12+02:00`. The scaffolded `server.py` then did:

```python
_MODIFIED_DT = datetime.fromisoformat(PAGE_DATES["modified"])
LAST_MODIFIED = format_datetime(_MODIFIED_DT, usegmt=True)
```

`email.utils.format_datetime(..., usegmt=True)` raises
`ValueError: usegmt option requires a UTC datetime` for any datetime whose
`tzinfo` is not `timezone.utc`. The call is at module scope, so the exception
kills the process before uvicorn binds a socket.

The failure mode is nastier than a plain crash because it is invisible until
deploy. A bare `docker build` with no `page-dates.json` takes the fallback path,
`datetime.now(timezone.utc)`, which is UTC and formats fine. The app only dies
once `make deploy` generates real dates from real commits, which for Markus are
always `+02:00`. So the skeleton appears healthy right up to the moment it is
deployed.

The Node variant of the same skeleton is immune, because
`new Date(x).toUTCString()` normalises silently. That is why the trap survived:
the Node path is the one that has been exercised.

## Decision

Normalise to UTC at the point of formatting, and say why in a comment at the call
site:

```python
_MODIFIED_DT = datetime.fromisoformat(PAGE_DATES["modified"]).astimezone(timezone.utc)
LAST_MODIFIED = format_datetime(_MODIFIED_DT, usegmt=True)
```

This is also what the HTTP specification requires independently of the crash: an
HTTP-date must be rendered in GMT (RFC 9110 section 5.6.7), so `usegmt=True` is
the correct call and the offset-carrying datetime was the bug, not the flag.

The alternatives were rejected:

- **Make `generate-page-dates.sh` emit UTC** (`%aI` to `date -u`, or `%cI` with a
  `TZ=UTC` prefix). This would fix the crash but changes a box-wide contract that
  other services already consume, and it discards genuine information: the local
  offset says something true about when the commit was made. Fixing the consumer
  is the narrower change.
- **Drop `usegmt=True`.** `format_datetime` would then render `+0200`, which is
  not a legal HTTP-date. Caches are entitled to treat it as invalid, so this
  trades a loud crash for silent cache misbehaviour, which is worse.

`scripts/smoke.sh` asserts that `Last-Modified` ends in `GMT` and that
revalidation returns 304. Both assertions fail closed if this regresses, and the
app not booting at all is itself caught, since every other assertion runs against
a live server.

## Consequences

- Anything else in this repo that renders a page date into an HTTP header must
  normalise first. The `meta` tags and the JSON-LD keep the offset form on
  purpose: ISO 8601 with an offset is correct there, and it carries more
  information than a UTC rendering.
- This is an upstream skeleton bug, not a Tankar bug, and it affects every future
  Python service scaffolded from the box. The fix belongs in `naustet-server`.
  Per the standing rules, an agent does not modify that repo, so it is Markus's
  call to carry the fix upstream after this PR merges. Until then, every new
  Python service on the box ships the crash.
- When `/` stops being static, in PR 6 when the list page arrives, the
  `Last-Modified` header and the 304 must be dropped entirely rather than fixed,
  because a git-derived validator would let caches revalidate stale data. The
  `meta` and JSON-LD stay. At that point this record still applies to the sitemap
  `<lastmod>`, which remains git-derived.
