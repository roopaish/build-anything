---
name: docker
description: Containerise a stack for one VPS with Docker Compose and Caddy - multi-stage Bun images that install only what the server needs, hardened containers (non-root, read-only, no capabilities), internal networks so the database has no route out, health-gated startup with a one-shot migration container, log rotation and memory limits. Use when writing a Dockerfile, compose file or reverse proxy config; for shipping it, see deploy.
---

# Docker

One VPS, Docker Compose, Caddy for TLS. Locally only the database runs in Docker (`docker compose up -d db`); the API and apps run with Bun for fast reloads. Production services sit behind `profiles: ["prod"]` so a plain `up` never starts them on a laptop.

## API image (multi-stage, built from the repo root)

```dockerfile
FROM oven/bun:1-alpine AS deps
WORKDIR /app
COPY package.json bun.lock bunfig.toml ./
COPY apps/api/package.json apps/api/package.json
COPY packages/zod/package.json packages/zod/package.json
# Only the API and what it imports; skips the apps.
RUN bun install --frozen-lockfile --filter api --production

FROM oven/bun:1-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY --from=deps /app/node_modules ./node_modules
COPY package.json tsconfig.base.json ./
COPY packages/zod ./packages/zod
COPY apps/api ./apps/api
WORKDIR /app/apps/api
RUN mkdir -p /data/uploads && chown bun:bun /data/uploads
USER bun
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --retries=5 CMD wget -qO- http://127.0.0.1:8080/health || exit 1
CMD ["bun", "src/index.ts"]
```

Pin the Bun minor to what CI uses. Comment anything surprising in the file (why one container, where migrations run).

## Compose patterns

```yaml
x-logs: &logs
  driver: json-file
  options: { max-size: "20m", max-file: "5" }

x-api: &api
  image: app-api:${TAG:-latest}
  build: { context: ., dockerfile: apps/api/Dockerfile }
  logging: *logs
  init: true
  read_only: true
  tmpfs: [/tmp]
  cap_drop: [ALL]
  security_opt: ["no-new-privileges:true"]
  env_file: [{ path: "${ENV_FILE:-.env.production}", required: false }]
  environment:
    NODE_ENV: production
    TRUST_PROXY: "true"                 # Caddy is the only way in and sets X-Forwarded-For
    BUN_RUNTIME_TRANSPILER_CACHE_PATH: "0"   # the file system is read-only

services:
  db:
    image: postgres:17-alpine
    ports: ["127.0.0.1:${POSTGRES_PORT:-5432}:5432"]   # local only; prod override publishes nothing
    healthcheck: { test: ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER}"], interval: 5s, retries: 20 }
    stop_grace_period: 60s
    mem_limit: ${DB_MEMORY:-1g}
    networks: [data, host]

  migrate:                      # applies migrations once and exits
    <<: *api
    profiles: ["prod"]
    restart: "no"
    command: ["bun", "src/db/migrate.ts"]
    depends_on: { db: { condition: service_healthy } }
    networks: [data]

  api:
    <<: *api
    profiles: ["prod"]
    restart: unless-stopped
    depends_on:
      db: { condition: service_healthy }
      migrate: { condition: service_completed_successfully }
    expose: ["8080"]
    mem_limit: ${API_MEMORY:-1g}
    networks: [data, edge]

  proxy:
    image: caddy:2-alpine
    profiles: ["prod"]
    depends_on: { api: { condition: service_healthy } }
    ports: ["80:80", "443:443", "443:443/udp"]
    cap_drop: [ALL]
    cap_add: [NET_BIND_SERVICE]
    read_only: true
    networks: [edge]

networks:
  data: { internal: true }   # no way out: the database and what talks to it
  host: {}                   # only for publishing Postgres on 127.0.0.1 locally
  edge: {}
  egress: {}                 # backups that copy off-server
```

Rules:

- **Every container**: non-root, `read_only` with a tmpfs for `/tmp`, `cap_drop: [ALL]` (add back only what's needed, with a comment), `no-new-privileges`, `mem_limit`, log rotation, `init: true` for proper signal handling, a health check, a `stop_grace_period` that fits its shutdown.
- **Startup is health-gated**: `depends_on` with `service_healthy` / `service_completed_successfully`, never bare ordering.
- **The database is on an internal network.** Production override removes the published port entirely.
- Secrets come from an env file that is never baked into the image; `.dockerignore` excludes every `.env*`.
- A local `docker-compose.override.yml` (git-excluded) can set `restart: "no"` so the dev DB doesn't start on boot.
- Staging is the same files with another `COMPOSE_PROJECT_NAME`, env file, database and volumes.

## Caddy

- One site block per host (root redirect, marketing site, API, each web app). TLS is automatic once DNS points at the server.
- Shared snippet: HSTS with subdomains, `nosniff`, strict referrer, `-Server`, zstd/gzip.
- SPA snippet: strict CSP (list each third-party origin explicitly), `frame-ancestors 'none'`, Permissions-Policy, `Cache-Control: no-cache` for the HTML, `immutable` for hashed assets, **a missing script or asset is a 404, never `index.html`**, `/.well-known/*` served as JSON for app links.
- API block: hide `/docs` and `/swagger.json`, cap request bodies.
- CI validates it: `caddy validate --config` in a container.

## Deploying

The `deploy` skill ships this: the deploy script with automatic rollback, Dokploy, staging, backups and restore drills, with template scripts to copy.

All shell scripts: `set -euo pipefail`, a usage line, shellcheck-clean (CI runs shellcheck).
