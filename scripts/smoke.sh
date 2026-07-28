#!/bin/sh
# Docker-free smoke test: boot the app directly with uvicorn and assert the
# contract the box conventions require. `make verify` is the real loop (it
# builds the image and dials 172.18.0.1:4024, the box's bridge gateway), but
# that needs a Docker daemon and the box's network. This target asserts the
# same behaviour anywhere Python runs, so CI and a laptop without Docker can
# both enforce it. Run by `make check` and by .github/workflows/ci.yml.
#
# Asserts, in order:
#   /healthz            200 "ok"
#   /robots.txt         200, text/plain, gated (Disallow: /), Sitemap: line
#   /sitemap.xml        200, application/xml, __LASTMOD__ placeholder stamped
#   /                   git-derived page-dates metadata present
#   /                   truthful Last-Modified, and a 304 when revalidated
set -eu
cd "$(dirname "$0")/.."

PORT="${SMOKE_PORT:-8080}"
BASE="http://127.0.0.1:${PORT}"

./scripts/generate-page-dates.sh
cat page-dates.json

python3 -c 'import json,sys; d=json.load(open("page-dates.json")); sys.exit(0 if d.get("created") and d.get("modified") else 1)'

# Deterministic regression guard for ADR 0001. The live page-dates.json only
# carries a non-UTC offset when the newest commit was authored outside UTC, so
# whether the crash path gets exercised would otherwise depend on who committed
# last. Import the app against a pinned +02:00 fixture instead.
python3 - <<'PY'
import json, pathlib, shutil, subprocess, sys, tempfile

src = pathlib.Path(".").resolve()
with tempfile.TemporaryDirectory() as td:
    d = pathlib.Path(td)
    for f in ("server.py", "robots.txt", "sitemap.xml"):
        shutil.copy(src / f, d / f)
    (d / "page-dates.json").write_text(json.dumps({
        "created": "2026-07-27T18:09:59+02:00",
        "modified": "2026-07-28T06:05:12+02:00",
    }))
    r = subprocess.run(
        [sys.executable, "-c", "import server; print(server.LAST_MODIFIED)"],
        cwd=d, capture_output=True, text=True,
    )
    if r.returncode != 0:
        sys.exit(
            "FAIL: the app does not import with non-UTC page dates "
            "(ADR 0001 regression)\n" + r.stderr
        )
    got = r.stdout.strip()
    want = "Tue, 28 Jul 2026 04:05:12 GMT"  # 06:05:12+02:00 rendered in UTC
    if got != want:
        sys.exit(f"FAIL: Last-Modified was {got!r}, expected {want!r}")
    print(f"OK: non-UTC page dates normalise to {got}")
PY

uvicorn server:app --host 127.0.0.1 --port "$PORT" --log-level warning &
APP_PID=$!
# shellcheck disable=SC2064
trap "kill $APP_PID 2>/dev/null || true" EXIT INT TERM

# Wait for the socket rather than sleeping a fixed guess.
i=0
until curl -fsS "$BASE/healthz" >/dev/null 2>&1; do
  i=$((i + 1))
  if [ "$i" -ge 50 ]; then
    echo "FAIL: app did not come up on $BASE within 10s" >&2
    exit 1
  fi
  sleep 0.2
done

fail() { echo "FAIL: $1" >&2; exit 1; }

# /healthz, unauthenticated, plain "ok". The Compose healthcheck probes this.
curl -fsS "$BASE/healthz" | grep -qx ok || fail "/healthz did not return exactly 'ok'"

# /robots.txt must be reachable even once the app is gated, and must reflect
# the gated posture (spec section 9).
robots=$(curl -fsS "$BASE/robots.txt") || fail "/robots.txt not served"
echo "$robots" | grep -q '^Disallow: /$' || fail "robots.txt is not gated (expected 'Disallow: /')"
echo "$robots" | grep -q '^Sitemap: https://tankar.msge.no/sitemap.xml$' || fail "robots.txt does not reference the sitemap"
curl -fsSI "$BASE/robots.txt" | grep -qi 'content-type: *text/plain' || fail "robots.txt content-type is not text/plain"

# /sitemap.xml carries an absolute https loc, and a real <lastmod>, not the placeholder.
sitemap=$(curl -fsS "$BASE/sitemap.xml") || fail "/sitemap.xml not served"
echo "$sitemap" | grep -q '<loc>https://tankar.msge.no/</loc>' || fail "sitemap.xml lacks an absolute https loc"
# Negative assertion: written as `if` because `grep && fail` under `set -e` is an
# AND-OR list whose overall status is grep's, so the good case would exit 1.
if echo "$sitemap" | grep -q '__LASTMOD__'; then
  fail "sitemap.xml still contains the __LASTMOD__ placeholder"
fi
echo "$sitemap" | grep -q '<lastmod>' || fail "sitemap.xml has no <lastmod>"
curl -fsSI "$BASE/sitemap.xml" | grep -qi 'content-type: *application/xml' || fail "sitemap.xml content-type is not application/xml"

# / carries the git-derived creation/modification metadata (naustet-server ADR 0015).
page=$(curl -fsS "$BASE/") || fail "/ not served"
echo "$page" | grep -q 'name="date"' || fail "page lacks meta name=date"
echo "$page" | grep -q 'name="last-modified"' || fail "page lacks meta name=last-modified"
echo "$page" | grep -q 'article:published_time' || fail "page lacks article:published_time"
echo "$page" | grep -q 'article:modified_time' || fail "page lacks article:modified_time"
echo "$page" | grep -q '"dateCreated"' || fail "page lacks JSON-LD dateCreated"
echo "$page" | grep -q '"datePublished"' || fail "page lacks JSON-LD datePublished"
echo "$page" | grep -q '"dateModified"' || fail "page lacks JSON-LD dateModified"

# Last-Modified must be a real HTTP-date in GMT, and revalidation must 304.
# This is the assertion that catches the usegmt crash (ADR 0001): a non-UTC
# page date kills the app at import, so the app would not have booted at all.
lm=$(curl -fsSI "$BASE/" | tr -d '\r' | sed -n 's/^[Ll]ast-[Mm]odified: //p')
[ -n "$lm" ] || fail "no Last-Modified header on /"
case "$lm" in
  *GMT) ;;
  *) fail "Last-Modified is not rendered as GMT: $lm" ;;
esac
code=$(curl -s -o /dev/null -w '%{http_code}' -H "If-Modified-Since: $lm" "$BASE/")
[ "$code" = "304" ] || fail "revalidation returned $code, expected 304"

echo "OK: healthz, robots.txt, sitemap.xml, page dates, Last-Modified + 304"
