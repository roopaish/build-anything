---
name: pick-stack
description: Decide what to build something with. Asks the user who it's for, the goal and the platforms before choosing any tech, then applies hard rules and a weighted scoring matrix to pick the stack (web, phone, desktop, API, landing page, monorepo or not) and writes the decision down. Use at the start of any new project, when adding a platform, or when someone asks "what should I use for X".
---

# Pick the stack

Never choose from the first sentence. "Build me a booking app" can be a phone app, a web app, a desktop tool or three of those sharing one API. Ask, then decide with the rules below, then confirm.

## 1. Intake: ask first

Use the question tool, at most four questions per round, and skip anything the user already said. Round one is always:

1. **Goal**: what does success look like in one sentence? (Who uses it, what they get done.)
2. **Platforms**: where will people use it? Web in a browser, iPhone/Android, desktop (Windows/macOS/Linux), API or CLI only, a public marketing site. Multi-select.
3. **Stage**: a prototype to test an idea, an internal tool, or a product with real users and money?
4. **Constraints**: existing code, a language the team knows, a deadline, a host they must use.

If the answer is "like <existing app>", ask whether to study it. On a yes, run `reverse-engineer-anything` on its shipped builds: its framework (an APK can reveal React Native + Hermes, Flutter or native code), its screens and routes, its endpoint list. Save the results to `docs/reverse-engineering/` and use them to scope features and screens. Build your own design, API and branding.

Round two only for what's still unclear and changes the decision:

- Signed-out traffic that must rank in search? (SEO → SSR/prerender or static pages.)
- Offline use, background work, push notifications, camera/location/files, OS integration (tray, global shortcuts, file associations)?
- Realtime (live updates, chat), payments, uploads, roles (customer / staff / admin)?
- Performance ceiling: huge lists, video, GPU drawing, long sessions all day (chat, editors)?
- Who maintains it? Solo, a small TypeScript team, or a team that can do Rust/Swift/Kotlin?

## 2. Hard rules (apply in order, they win over scores)

| If | Then |
| --- | --- |
| Only public pages (marketing, legal, help), no signed-in state | Static HTML/CSS/JS (`landing-page`). Award-level showcase → `awwwards` skill. |
| Users, shared data, payments or sync across devices | A backend: Bun + Hono + zod-openapi + Drizzle + Postgres (`api`, `postgres`). |
| Two or more deployables, or a contract shared by client and server | Bun workspace monorepo (`monorepo`). |
| iPhone and/or Android | Expo + Expo Router (`expo-app`). Its web output covers a web version of the same app for free. |
| Web only, signed-in app | React + Vite SPA (`web-app`). |
| Web only, some pages must rank or paint fast for signed-out visitors | Same SPA, plus prerender (static) or SSR on **those pages only** (`web-app`). Never SSR the whole app by default. |
| Admin/staff panel | Same tech as the main client if it shares components (an Expo client gets an Expo web admin); otherwise React + Vite. |
| Desktop | Run the desktop decision in `desktop-app` (GPUI vs Tauri vs Electron). |
| Phone + desktop + web, all first-class, long-lived, performance-critical, team can do Rust | Shared Rust core (the Discord route): GPUI desktop, native views on iOS/Android over the core, Wasm on web. See `desktop-app`. Only with that team; otherwise Expo + Tauri sharing TypeScript. |
| API or CLI only | Bun + Hono for HTTP; a Bun script or Rust binary for CLIs (Rust when it ships to machines without Bun). |

Always, whatever the stack: `security`, `e2e`, `critique-loop`.

## 3. Scoring matrix (only when a choice is still open)

Score each candidate 1–5 per criterion, multiply by the weight, add up. Set weights from the intake answers; defaults:

| Criterion | Default weight | Raise when |
| --- | --- | --- |
| Reaches the platforms asked for | 3 | always the first filter |
| Time to first useful version | 2 | prototype, deadline |
| Fits the team's languages | 2 | small team, no Rust/Swift/Kotlin |
| Runtime performance and memory | 1 | all-day apps, big lists, video, GPU |
| Native feel and OS integration | 1 | desktop power users, phone-first |
| Code shared across platforms | 1 | 3+ platforms |
| SEO and first paint for strangers | 1 | growth depends on search |
| Install size and startup | 1 | desktop, low-end phones |
| Maturity and docs | 2 | product with real users and money |

A gap under 10% is a tie: pick the one closer to the defaults in `CLAUDE.md`, because fewer stacks across projects means reused skills, components and tests.

Worked example, desktop chat client, small TypeScript team, ship in 2 months:
Tauri (React UI) 3·5 + 2·4 + 2·5 + 1·4 + 1·3 + 1·4 + 1·1 + 1·5 + 2·4 = 58. GPUI 3·5 + 2·2 + 2·1 + 1·5 + 1·5 + 1·3 + 1·1 + 1·5 + 2·2 = 44. Electron 3·5 + 2·5 + 2·5 + 1·2 + 1·3 + 1·4 + 1·1 + 1·1 + 2·5 = 56. → Tauri. The same app with a Rust team and a two-year horizon flips toward GPUI once "fits the team" and "performance" weigh more.

## 4. Write it down and confirm

Create `docs/DECISIONS.md`:

| Topic | Decision | Work it creates |
| --- | --- | --- |
| Platforms | iOS, Android, web (same Expo code) | Expo app, EAS profiles |
| Backend | Bun + Hono + Postgres | API package, compose file |

Add a line for each open question with a default and `TODO(owner)`. Show the user the table and the one-paragraph reason (and the matrix if you used it), and wait for a yes before scaffolding. Changing a decision later means editing the table, not just the code.

## 5. Then

Order of work: `monorepo` layout → `zod-contracts` → `postgres` schema → `api` slice → client (`expo-app` / `web-app` / `desktop-app`) → `e2e` for that slice → next slice → `landing-page` → `docker` deploy → `critique-loop` on every area.
