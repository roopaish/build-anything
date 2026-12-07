# build-anything

A `CLAUDE.md` and 15 [Claude Code](https://docs.claude.com/en/docs/claude-code) skills that take Claude from "I need X" to a shipped, tested result: it asks before choosing a stack, builds in vertical slices, tests every flow end to end, scores the work until it reaches 10/10, and deploys it with backups and rollback.

The opinions come from building and shipping a real product: a Bun monorepo, a Hono + zod-openapi API, Postgres with Drizzle, several Expo apps for iOS, Android and web, a static marketing site, Docker + Caddy on one VPS, Playwright + Maestro e2e, security re-audits and screenshot-driven UI critique. Where the stack differs for your project, `pick-stack` decides with you first.

## Install

**For one project.** Copy `CLAUDE.md` to the project root and `skills/` to `.claude/skills/`:

```bash
git clone https://github.com/roopaish/build-anything.git
cp build-anything/CLAUDE.md your-project/
mkdir -p your-project/.claude && cp -R build-anything/skills your-project/.claude/skills
```

**For every project.** Copy the skills into your personal skills folder:

```bash
mkdir -p ~/.claude/skills && cp -R build-anything/skills/* ~/.claude/skills/
```

**To try it.** Start Claude Code inside this folder: `CLAUDE.md` loads, and `.claude/skills` links to `skills/`.

Then describe what you want ("a booking app for a small clinic", "a desktop markdown editor"). Claude starts with `pick-stack`: it asks about the goal, the platforms and the constraints, picks the stack with hard rules and a scoring matrix, writes `docs/DECISIONS.md` and waits for your yes.

## Skills

| Skill | What it decides or builds |
| --- | --- |
| `pick-stack` | Intake questions, judgement rules, weighted matrix, decision record |
| `monorepo` | Bun workspaces, `apps/` + `packages/`, root scripts, CI jobs |
| `zod-contracts` | Shared schemas, bounds, PATCH without defaults, env validation |
| `api` | Hono + zod-openapi routes, errors, auth, generated TanStack Query client |
| `postgres` | Drizzle schema, migrations, ledger money, row locks, seeds, backups |
| `docker` | Hardened images and compose, internal networks, Caddy |
| `deploy` | Deploy script with automatic rollback, Dokploy, staging, encrypted backups, restore drills, monitoring. Ships template scripts |
| `expo-app` | iOS/Android/web from one Expo codebase, sessions, release guards, EAS |
| `web-app` | React + Vite SPA; prerender or SSR only on the pages that need it |
| `landing-page` | Static marketing/legal site sharing the app's tokens |
| `desktop-app` | GPUI vs Tauri vs Electron, and how to build each |
| `security` | The checklist and SECURITY.md pattern, re-audit rounds |
| `ui-build-iterate` | Direction, Pinterest and Dribbble research, tokens, primitives, screenshots, before/after |
| `critique-loop` | Rubrics, rounds and an independent reviewer until 10/10 |
| `e2e` | Playwright + Maestro + API tests, always |

`CLAUDE.md` also points at a few optional skills when they're installed (`reverse-engineer-anything`, `unslop`, `awwwards`, `jury`, `break-ui`, `animate`, `animate-expo`, `emil-design-eng`). Nothing breaks without them.

## Contributing

Issues and pull requests are welcome. Keep the writing style: short sentences, plain words, rules with the reason next to them.

## License

MIT
