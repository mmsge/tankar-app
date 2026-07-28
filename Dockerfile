FROM python:3.12-alpine
WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
# Copy robots.txt + sitemap.xml too — a selective COPY that omits them ships 404s.
COPY server.py robots.txt sitemap.xml ./
# Git-derived site dates, written by scripts/generate-page-dates.sh (run by
# `make deploy`/`make verify` — the image has no .git). The trailing glob makes
# the COPY a no-op when the file is absent, so a bare `docker build` still
# works; the app then falls back to boot time.
COPY page-dates.jso[n] ./
EXPOSE 8080
CMD ["uvicorn", "server:app", "--host", "0.0.0.0", "--port", "8080"]
