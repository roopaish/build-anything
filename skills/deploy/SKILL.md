---
name: deploy
description: Ship a Docker Compose stack to a server and keep it running - a deploy script that checks the env file, tags releases by commit, migrates, health-checks through the proxy and rolls itself back; manual rollback and pruning; Dokploy as the managed alternative; staging on the same files; encrypted nightly backups copied off-server, restores and monthly restore drills; monitoring; and CI checks for the deploy files. Ships ready-to-adapt scripts in templates/. Use when deploying for the first time, adding staging, setting up backups, or moving to Dokploy.
---

# Deploys, backups and staging

The `docker` skill builds the images and compose file. This one ships them and keeps them alive. Copy `templates/deploy/` into the project as `deploy/`, then adapt the lines marked `Adapt:`.

Two ways to run production. Pick one per server, never both:

| | Plain VPS (`deploy/deploy.sh`) | Dokploy |
| --- | --- | --- |
| TLS | Caddy | Traefik (Dokploy's), Caddy behind it on plain HTTP |
| Env checks before build | `preflight.sh` | Only what the API checks at startup |
| Failed release | Rolls back by itself | Redeploy an older commit by hand |
| Backups | Built-in container (below) | Dokploy volume backups to S3 |
| Good for | Full control, cheapest | A UI, several apps on one box, auto deploy on push |

## The files

```
deploy/
  lib.sh              shared: reads the env file, dc() wrapper, release state, health checks
  preflight.sh        refuses placeholders, weak DB password, missing hosts, low disk, unencrypted backups
  deploy.sh           the release (steps below)
  switch.sh           runs a release that is already built
  rollback.sh         back to the previous release (or a named one)
  prune.sh            keeps the newest five releases, never current or previous
  build-release.sh    builds every web app into one folder per app
  compose.prod.yml    server override: the database has no published port and no route out
  Caddyfile           API, one block per web app, optional static site
  backup/             backup image and script: nightly, once, list, restore, drill
  backup.env.example  passphrase, ping URL, rclone remote (kept out of the API's env)
  restore.sh          restore with a safety backup first
  restore-drill.sh    restore into a scratch database, check it, drop it
  dokploy/            compose.yml and web.Dockerfile for Dokploy
```

`templates/ci-deploy-files.yml` is the CI job that checks all of them.

## What `deploy.sh .env.production` does

1. `preflight.sh`: every required key set, no `example.com` or `TODO` left (prints names, never values), `PUBLIC_URL` matches `API_HOST`, every web host is in `CORS_ORIGINS`, 5 GB free, backups encrypted outside staging.
2. Tag = short commit sha. Uncommitted changes stop it unless `ALLOW_DIRTY=1`, which adds `-dirty-<time>`.
3. Build the images, then import the API's settings module inside the new image. A missing setting fails here, not after the switch.
4. Build the web apps into `releases/<tag>.part-<pid>`, then `mv` to `releases/<tag>`. A half-built release is never live. On a small server, build on a laptop with `build-release.sh` and deploy with `WEB_FROM=<folder>`.
5. Start the database, take a backup if a release is already running, run the one-shot `migrate` container. A failed migration leaves the running release alone.
6. Put the web files in place (hashed assets first, `index.html` last, old hashed files kept for open tabs), start, wait for `/health` inside the container, then through Caddy with the real certificate.
7. Not healthy: print the logs, switch back to the previous tag and say so. The new migrations stay applied, which is why every migration must work with the release before it: add a column first, drop it a release later.

Scripts read the env file with `grep`, never `source`: secrets can hold any character.

## First deploy (write this into the project's `docs/DEPLOY.md`)

1. `TODO(owner)`: a VPS (2 vCPU, 4 GB to start) with Docker and Git. Only 22, 80 and 443 (also UDP) open.
2. `TODO(owner)`: DNS for every host. Keep them all on one registrable domain: cookie sign-in with `SameSite=Strict` only works between hosts of the same site.
3. Clone, fill in `.env.production` from `.env.example`, then `deploy/deploy.sh .env.production`.
4. Create the first admin with a one-line SQL insert, documented in `DEPLOY.md`. The seed script refuses to run in production.

## Dokploy

1. Dokploy installed, 4 GB RAM at least (the web build runs on the server), DNS as above.
2. Create a project, then a **Compose** service from the Git repo, compose path `deploy/dokploy/compose.yml`. Leave **Isolated Deployments** off: it gives the database a network with a way out.
3. **Environment**: paste every key from `.env.example`, filled in.
4. **Domains**: one per host, all on service `web`, port 80, HTTPS with Let's Encrypt. Never point a domain at `api` directly: Caddy hides the API docs, caps uploads and sets the real client address the rate limits count.
5. Deploy. Migrations run before the API starts; a failed one leaves the old containers running.
6. **Volume Backups**: schedule the database and uploads volumes to S3 nightly, and restore one once to prove it works.
7. If Cloudflare proxies the domain, the proxy sees Cloudflare's addresses: keep the records DNS-only, or trust Cloudflare's ranges in Caddy.

The web image gets the env file as a build secret (`--mount=type=secret`), so only public values end up in it. Give the API a network alias with the project's name: `api` alone can resolve to another app's container on Dokploy's shared network.

## Staging

Same files, another env file (`.env.staging`) with its own `COMPOSE_PROJECT_NAME`, so it has its own containers and volumes. A separate small server is best.

- `APP_ENV=staging` is what allows sandbox payment keys and a console SMS or email provider, which prints sign-in codes to the log and can show them in the app. Production refuses all of these at startup.
- `SEED_DEMO=1` loads demo data once, into an empty database (`seed.ts --if-empty`). Later deploys leave it alone. Remove it before real users arrive.
- Use only temporary subdomains for trials, never the production domain's apex.

## Backups (`BACKUPS=on`)

Off by default. With it off, deploys warn before migrating and the restore scripts refuse to run.

- A `backup` container (Postgres image of the same major version, plus openssl, rclone and curl) runs once a night at `BACKUP_HOUR_UTC`.
- Each run: `pg_dump --format=custom`, checked with `pg_restore --list`, then a tar of the uploads volume. The dump comes first, so every file it mentions is in the archive.
- Encrypted with `BACKUP_PASSPHRASE` (AES-256, PBKDF2). Outside staging a backup without a passphrase is refused. Keep a copy of the passphrase off the server: lose it and the backups are gone.
- The checksum file is written last, so a half-finished backup never looks restorable.
- Copied off-server with rclone (any S3-compatible bucket), kept 60 days there and 14 on the server. Unencrypted backups are never copied off.
- Pings `BACKUP_PING_URL` (healthchecks.io or similar) on start, success and failure; it alerts when a night is missed.
- `restore.sh`: asks you to type the project name, takes a safety backup, stops the API, restores in one transaction, runs migrations to bring an older dump up to date, starts and health-checks.
- `restore-drill.sh`: restores into a scratch database, counts rows in `DRILL_TABLES`, checks that every uploaded file the database names is in the archive, then drops it. Run it monthly. A backup you have never restored is a hope, not a backup.

## Monitoring

- Uptime: an outside check on `https://API_HOST/health` every minute, expecting 200, plus one per web host.
- Errors: a webhook for server errors (and stuck payments, if any), Sentry optional.
- Backups: the ping URL above.
- Disk: alert at 80% from cron: `[ "$(df --output=pcent / | tail -1 | tr -dc 0-9)" -lt 80 ] || curl -fsS "$ALERT_URL" -d "disk is filling up"`.
- Logs: one JSON line per request with a request id, also returned as `X-Request-Id`. Docker keeps 5 × 20 MB per container.

## CI

`templates/ci-deploy-files.yml`: shellcheck every script, `docker compose config -q` for both compose files, `caddy validate` with test hosts, build the API and backup images and check native modules load. Run the full deploy once on a throwaway machine with `ALLOW_SELF_SIGNED=1` before the first real one: a deploy, a backup, an encrypted restore, a drill, a broken release that rolls itself back, and a manual rollback.

## Say what wasn't verified

A local trial proves the scripts, not the server. Real certificates, real SMS or email, live payments and the off-site bucket need the owner's accounts. List them in `DEPLOY.md` as `TODO(owner)`.
