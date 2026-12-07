---
name: monorepo
description: Lay out a Bun workspace monorepo with apps/ and packages/, shared zod contracts, a generated API client, shared UI and shared session code, and root scripts that run across packages with --filter instead of Turborepo. Use when a project has two or more deployables (API + app, several apps) or a contract shared by client and server.
---

# Monorepo

Bun is the runtime, package manager, test runner and task runner. `bun run --filter` runs scripts across packages in dependency order, so there is no Turborepo, Nx or Lerna.

## Layout

```
apps/
  api/        Bun + Hono + zod-openapi, Drizzle on Postgres (DB code lives here, nowhere else)
  customer/   a client app (Expo, Vite or desktop)
  admin/      another client
  site/       static marketing site (plain files)
packages/
  zod/        shared request/response schemas        @repo/zod
  api/        generated query hooks + typed fetcher    @repo/api
  ui/         design tokens and primitives             @repo/ui
  shared/     session, sign-in, formatters, config     @repo/shared
docs/         DECISIONS, SECURITY, DEPLOY, OPERATIONS, critique/
e2e/          Playwright specs, Maestro flows, the test stack
deploy/       Caddyfile, deploy/rollback/backup scripts
```

Rules:

- **Apps never import from other apps.** Anything two apps need moves to `packages/`.
- **`packages/zod` has one dependency: zod.** The API image installs only `api` + `zod` (`bun install --filter api --production`), so a fat shared package bloats the server.
- **DB code lives only in `apps/api`.** Clients get types through the generated client, never by importing the schema.
- **Package names are `@repo/<name>`**, `"private": true`, `"type": "module"`, `"exports": { ".": "./src/index.ts" }` (TypeScript source, no build step; Bun and Metro read it directly).
- Workspace deps are `"@repo/zod": "workspace:*"`.

## Root files

`package.json`:

```json
{
  "private": true,
  "workspaces": ["apps/*", "packages/*"],
  "scripts": {
    "dev": "bun run --filter api --filter customer --filter admin dev",
    "dev:api": "bun run --filter api dev",
    "typecheck": "bun run --filter '*' typecheck",
    "lint": "eslint apps packages --max-warnings 0",
    "test": "bun run --filter @repo/zod --filter @repo/shared test && bun run --filter api test",
    "api:gen": "bun run --filter api openapi:export && bun run --filter @repo/api api:gen",
    "db:generate": "bun run --filter api db:generate",
    "db:migrate": "bun run --filter api db:migrate",
    "db:seed": "bun run --filter api db:seed",
    "db:setup": "bun run db:migrate && bun run db:seed",
    "e2e": "bun run e2e:build && playwright test",
    "smoke": "bun apps/api/scripts/smoke.ts"
  },
  "overrides": { "react": "<exact>", "react-dom": "<exact>" }
}
```

- `overrides` pins React to one copy. Two copies break native builds and hooks.
- `bunfig.toml`: `[install] linker = "hoisted"` (React Native's tooling expects hoisted `node_modules`).
- `tsconfig.base.json`: `strict`, `moduleResolution: "bundler"`, `isolatedModules`, `noEmit`, `target: ES2022`. Every package extends it and has its own `typecheck` script (`tsc --noEmit`).
- One flat ESLint config at the root. Generated code is ignored. `--max-warnings 0`: a warning is a failure.
- `.dockerignore` excludes `node_modules`, `.expo`, `dist`, `docs`, `.e2e`, all `.env*`, `.git`.

## Scripts every package has

`dev`, `typecheck`, and `test` where it has tests. The API adds `openapi:export`, `db:*`. Apps add `build:web` or `build`.

## CI (one workflow, three jobs)

1. **check**: install with `--frozen-lockfile`, typecheck, lint, unit + integration tests against a Postgres service, **generated client is up to date** (hash `packages/api/src/queries/*`, run `api:gen`, compare), smoke test against a running API, web builds.
2. **e2e**: its own Postgres on its own port, build the apps, Playwright, upload report/traces/videos on failure.
3. **deploy-files**: shellcheck the scripts, `docker compose config -q`, validate the Caddyfile, build the images and check native deps load (e.g. `sharp`).

## Adding a package

1. `mkdir packages/<name>`, `package.json` as above, `tsconfig.json` extending the base.
2. Add it to the root `test`/`typecheck` filters if it has tests.
3. If the API image needs it, add its `package.json` to the Dockerfile's deps stage and the folder to the copy stage.
