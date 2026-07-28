"""Minimal FastAPI starter so the skeleton builds, boots and passes `make verify`
out of the box. Replace with the real service — but keep /healthz, /robots.txt,
/sitemap.xml and the git-derived page dates reachable (box conventions;
naustet-server ADR 0015 / msge-no ADR 0004).

Discoverability files are served verbatim from the repo root. Every service on the
box exposes robots.txt + sitemap.xml (see naustet-server/NEW-SERVICE.md). Keep them
public even if the rest of the app is auth-gated, and remember to COPY them into
the image (the Dockerfile already does).
"""
import json
import pathlib
from datetime import datetime, timezone
from email.utils import format_datetime, parsedate_to_datetime

from fastapi import FastAPI, Request, Response
from fastapi.responses import HTMLResponse, PlainTextResponse

HERE = pathlib.Path(__file__).parent
app = FastAPI()


def _page_dates() -> dict:
    """Site created/modified from git history, written by
    scripts/generate-page-dates.sh at deploy — the image has no .git, so the
    file is generated on the checkout and COPY'd in. Boot-time fallback when
    absent (e.g. a bare `docker build` that skipped the script)."""
    try:
        d = json.loads((HERE / "page-dates.json").read_text())
        return {"created": d["created"], "modified": d["modified"]}
    except (OSError, ValueError, KeyError):
        now = datetime.now(timezone.utc).isoformat()
        return {"created": now, "modified": now}


PAGE_DATES = _page_dates()
# generate-page-dates.sh writes git's %aI, which keeps the committer's local UTC
# offset (+02:00 from Norway). Normalise to UTC before formatting: an HTTP-date
# must be rendered as GMT (RFC 9110), and format_datetime(usegmt=True) raises
# ValueError on any non-UTC datetime, which would kill the app at import time.
# See docs/decision-records/0001-page-dates-utc-normalisation.md.
_MODIFIED_DT = datetime.fromisoformat(PAGE_DATES["modified"]).astimezone(timezone.utc)
LAST_MODIFIED = format_datetime(_MODIFIED_DT, usegmt=True)

PAGE = f"""<!DOCTYPE html>
<html lang="nn">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="date" content="{PAGE_DATES['created']}">
  <meta name="last-modified" content="{PAGE_DATES['modified']}">
  <meta property="article:published_time" content="{PAGE_DATES['created']}">
  <meta property="article:modified_time" content="{PAGE_DATES['modified']}">
  <script type="application/ld+json">{{"@context":"https://schema.org","@type":"WebSite","name":"tankar","url":"https://tankar.msge.no/","dateCreated":"{PAGE_DATES['created']}","datePublished":"{PAGE_DATES['created']}","dateModified":"{PAGE_DATES['modified']}"}}</script>
  <title>tankar</title>
</head>
<body>
  <h1>tankar</h1>
  <p>tankar is running.</p>
</body>
</html>
"""


# Every route below answers GET and HEAD. FastAPI's APIRoute, unlike Starlette's
# plain Route, does not add HEAD alongside GET, so a bare @app.get 405s on HEAD.
# That matters because `curl -sI https://tankar.msge.no` is the verification
# command the box PR templates tell a reviewer to run, and a 405 there reads as a
# broken deploy. h11 suppresses the body on HEAD, so the handlers need no change.
_GET = ["GET", "HEAD"]


@app.api_route("/healthz", methods=_GET, response_class=PlainTextResponse)
def healthz() -> str:
    return "ok"


def _static(name: str, media: str) -> Response:
    try:
        body = (HERE / name).read_text()
    except OSError:
        return Response("not found", status_code=404)
    # The sitemap's __LASTMOD__ placeholder is stamped with the site's
    # git-derived modified date.
    body = body.replace("__LASTMOD__", PAGE_DATES["modified"])
    return Response(body, media_type=media)


@app.api_route("/robots.txt", methods=_GET)
def robots() -> Response:
    return _static("robots.txt", "text/plain; charset=utf-8")


@app.api_route("/sitemap.xml", methods=_GET)
def sitemap() -> Response:
    return _static("sitemap.xml", "application/xml; charset=utf-8")


@app.api_route("/", methods=_GET)
def root(request: Request) -> Response:
    # The starter page is static, so a git-derived Last-Modified (+ 304) is
    # truthful. DROP the header if this page ever renders DB/live data — a git
    # validator would let caches revalidate stale content; keep the meta/JSON-LD.
    ims = request.headers.get("if-modified-since")
    if ims:
        try:
            if parsedate_to_datetime(ims) >= _MODIFIED_DT.replace(microsecond=0):
                return Response(status_code=304)
        except (TypeError, ValueError):
            pass
    return HTMLResponse(PAGE, headers={"Last-Modified": LAST_MODIFIED})
