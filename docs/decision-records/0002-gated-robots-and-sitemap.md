# 0002. Keep a sitemap and a Sitemap reference on a fully disallowed origin

**Status:** Accepted
**Date:** 2026-07-28
**Contributors:** Claude (agent decision, no human input on the technical choice)
**Topics:** discoverability, robots, sitemap, conventions, privacy

## Context

Two requirements that are each sensible alone contradict each other for Tankar.

The pilot spec (section 9) and the agent handoff both require
`robots.txt` to be `User-agent: * / Disallow: /`, because the service is gated
and there is nothing here for a crawler.

The box conventions separately require that every service serve a valid
`robots.txt` **and** `sitemap.xml`, that `robots.txt` reference the sitemap, that
the sitemap use absolute `https://` URLs with a truthful `<lastmod>`, and that
the sitemap **not** list private, auth-gated, or API URLs.

For Tankar every URL is behind the bearer token. Taken literally, the conventions
produce a sitemap with no entries, referenced by a robots file that forbids
fetching it. Three options, and no way to satisfy all the text at once.

## Decision

Keep `Disallow: /`. Keep the `Sitemap:` line. List the origin root, and only the
origin root, with its git-derived `<lastmod>`.

The reasoning is that the requirement the conventions are really making is
structural: both files must exist, be valid, carry correct content-types, and
keep returning 200 even when the rest of the app is gated. That last clause is
the one with teeth, because a selective Dockerfile `COPY` that omits them ships
404s and fails the box audit. A sitemap listing `https://tankar.msge.no/`
discloses nothing that DNS and the TLS certificate transparency log do not
already publish, so the privacy cost is zero.

The alternatives were rejected:

- **An empty `<urlset>`.** Valid XML and arguably the most literal reading of
  "do not list gated URLs", but it makes the file inert. A future reviewer
  cannot tell an intentionally empty sitemap from a generation bug, and the
  `<lastmod>` assertion in `scripts/smoke.sh` would have nothing to check, so
  the page-dates plumbing would lose its cheapest regression test.
- **Drop the `Sitemap:` line from `robots.txt`.** Consistent, since crawlers are
  forbidden anyway, but it breaks the convention's explicit "robots.txt
  references the sitemap" for a gain of nothing. The line costs one row and
  keeps this service diffable against every other one on the box.
- **Serve a public landing page and gate only `/api/`.** This would make the
  conventions fit without contortion, but it invents product surface the spec
  does not ask for, and section 5 is explicit that the capture screen is a
  textarea and a button.

## Consequences

- The capture endpoint, the list page that arrives in PR 6, and anything else
  behind the token stay out of the sitemap permanently. When PR 6 adds the list
  page, it does not get a sitemap entry.
- `robots.txt` here is a politeness signal, not access control. It stops
  well-behaved crawlers and nothing else. The actual gate is the bearer token,
  and the threat model in spec section 9 is drive-by bots rather than a targeted
  adversary. Do not let the presence of `Disallow: /` be mistaken for security.
- If Tankar ever grows a genuinely public page, this record should be superseded
  rather than edited, and `robots.txt` flipped to the public posture the skeleton
  ships by default.
