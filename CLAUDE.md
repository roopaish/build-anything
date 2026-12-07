# Build anything

How to go from "I need X" to something shipped, tested and scored 10/10. The opinions come from building and shipping a production app: a Bun API, several Expo apps, a static marketing site, Postgres, Docker and Playwright/Maestro e2e.

## The loop, every time

1. **Ask before choosing.** Never pick a stack from the first sentence. Run the `pick-stack` skill: ask who it's for, what the goal is, and which platforms (web, phone, desktop, API only). Ask at most four questions at once; skip the ones the user already answered.
2. **Decide on paper.** `pick-stack` turns the answers into a stack with its judgement rules and scoring matrix. Write the result to `docs/DECISIONS.md` (topic, decision, work it creates) and confirm it with the user before writing code.
3. **Lay out the repo.** Two or more deployables, or one shared contract → `monorepo`. One deployable → a single package, same conventions.
4. **Contracts first.** Shapes live in zod (`zod-contracts`) before any endpoint or screen uses them.
5. **Build in vertical slices.** One flow end to end (schema → table → endpoint → generated client → screen → e2e test) before the next flow. Never all endpoints, then all screens.
6. **Test every slice end to end** (`e2e`). A flow without an e2e test isn't done.
7. **Critique to 10/10** (`critique-loop`). UI, security, API, accessibility, performance and tests each get scored with evidence, fixed and re-scored until 10, then checked by an independent reviewer that never saw the code.
8. **Ship** (`docker` for images, `deploy` for servers, backups and staging, plus `expo-app` for stores, `desktop-app` for installers).

## Skills

| Skill | Use when |
| --- | --- |
| `pick-stack` | Any new project or new platform. The intake questions and the judgement system. |
| `monorepo` | Laying out apps and shared packages, workspace scripts. |
| `zod-contracts` | Request/response shapes, env validation, form validation. |
| `api` | HTTP endpoints, OpenAPI, generated clients, auth on routes. |
| `postgres` | Schema, migrations, money, locking, seeds, test databases, backups. |
| `docker` | Images, compose, reverse proxy. |
| `deploy` | Deploys with rollback, Dokploy, staging, backups and restore drills. |
| `expo-app` | iOS + Android (+ web) from one codebase. |
| `web-app` | Web-only apps: React + Vite, SSR only on the pages that need it. |
| `landing-page` | Marketing, legal and help pages. |
| `desktop-app` | Desktop: Rust core + GPUI (the Discord route), Tauri or Electron. |
| `security` | Every project, from the first endpoint. The checklist the security score uses. |
| `ui-build-iterate` | Building any screen: research similar UIs on Pinterest and Dribbble first, then iterate with screenshots. |
| `critique-loop` | Scoring anything to 10/10 with an independent reviewer. |
| `e2e` | Always. Playwright for web, Maestro for phones, API integration tests. |

When the user says "like <existing app>", use `reverse-engineer-anything` on that app's shipped builds (APK/IPA, Electron bundle, web app) to scope features, flows and endpoints before deciding anything. Save what it finds in `docs/reverse-engineering/` and design your own API and UI from it; never copy the app's branding, assets or code.

Other skills worth reaching for when they're installed (not part of this repo): `unslop` (before finishing any UI), `awwwards` and `jury` (landing pages that must impress, and scoring them), `break-ui` (worst-case data), `animate` / `animate-expo` (motion), `emil-design-eng` (interaction polish).

## Non-negotiables

- **Current docs over memory.** Frameworks move fast (Expo every SDK, Vite, Hono, Drizzle, GPUI). Before using an API, read the version in the lockfile and fetch that version's docs. For Expo: `https://docs.expo.dev/llms.txt`.
- **Install through the platform's resolver**: `bunx expo install` in Expo apps, `bun add` elsewhere, `cargo add` in Rust.
- **One source of truth per thing.** Shapes in `packages/zod`. Colours in one theme file (the landing page copies it and says so). Money rules on the server. Settings checked once at startup.
- **Animate with CSS on web and Reanimated on native.** Reanimated doesn't work well on web, so shared Expo code puts every motion primitive behind one API: a Reanimated file for native and a CSS `.web.tsx` twin, both using the same duration and curve tokens (`expo-app`).
- **The server decides.** Prices, permissions, payment status and anything worth money are computed and checked on the server, never trusted from a client.
- **Find things as a screen reader does.** UI is addressed by role and label in tests, so accessibility and tests reinforce each other.
- **Done means verified.** Typecheck, lint, unit/integration tests, e2e and the critique scores pass. Say what wasn't verified (a real phone, a real gateway, a real deploy) in plain words.
- **Write it down where the next person looks.** `README.md` (setup, run, checks), `docs/DECISIONS.md`, `docs/SECURITY.md` (what protects what, and the test that fails if it breaks), `docs/critique/*.md` (scores per round), `e2e/README.md` (what covers what). `TODO(owner)` marks anything that needs an account, a domain or a decision from a human.
- **Plain writing.** Short sentences, sentence case, no marketing words, in code comments, docs and UI copy alike. Comments say why, not what.

## Default stack at a glance

| Need | Default | Skill |
| --- | --- | --- |
| Runtime, package manager, test runner, workspaces | Bun | `monorepo` |
| API | Hono + `@hono/zod-openapi`, Scalar docs in dev | `api` |
| Shapes | zod 4, shared package | `zod-contracts` |
| Database | Postgres 17 + Drizzle (bun-sql driver), drizzle-kit migrations | `postgres` |
| Client data | openapi-codegen → TanStack Query hooks | `api` |
| Phone apps | Expo + Expo Router (+ web from the same code) | `expo-app` |
| Web-only app | React + Vite SPA; SSR/prerender per page only where needed | `web-app` |
| Marketing site | Static HTML + one CSS file + a little JS, served by Caddy | `landing-page` |
| Desktop | Decided per project in `desktop-app` (GPUI, Tauri or Electron) | `desktop-app` |
| Hosting | One VPS, Docker Compose, Caddy for TLS (or Dokploy) | `docker`, `deploy` |
| E2E | Playwright (web, axe), Maestro (native), bun test (API) | `e2e` |
