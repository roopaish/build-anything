---
name: e2e
description: End-to-end testing that is always part of the work - Playwright driving production builds of every web app against a real API and a throwaway Postgres with the production CSP, per-test isolated worlds, a control server to move time, failure on any page error, 5xx or CSP violation, axe on every screen, multi-app interaction tests, Maestro flows mirroring every web test on real phone builds with a coverage check, API integration tests, a smoke script, CI jobs and videos. Use for every feature, every bug fix, and before calling anything done.
---

# End-to-end tests, always

A feature isn't done until an e2e test walks it the way a user would. A bug isn't fixed until a test reproduces it. Three layers, all in CI:

| Layer | Tool | Where | Covers |
| --- | --- | --- | --- |
| API integration | `bun test` | `apps/api/test` | rules, races, permissions on every endpoint |
| Web e2e | Playwright | `e2e/tests` | every flow in every web app, across apps |
| Phone e2e | Maestro (maestro-runner) | `e2e/maestro` | the same flows on Android/iOS builds |

Plus `scripts/smoke.ts`: the main lifecycle against a running API, run in CI.

## The test stack (`e2e/support`)

- `stack.ts` (Playwright's `webServer`): starts a **control server**, the API with test env (mock payments, raised OTP limits, own port), and a static server per **exported production build** of each app. Ready signal on a port.
- Its own Postgres on its own port and database (`app_e2e` on 5499), never the dev database. `--env-file=/dev/null` so a local `.env` can't leak in.
- The static servers send the **production CSP**, so a CSP regression fails tests.
- `control.ts`: test-only endpoints to make worlds, move the clock, run the sweeper, read rows. Never shipped.
- `build.ts`: exports each app against the test API (`bun run e2e:build [app]`); rebuild after changing an app.

## Playwright config

```ts
export default defineConfig({
  testDir: "e2e/tests",
  outputDir: ".e2e/results",
  fullyParallel: true,
  workers: process.env.CI ? 2 : 4,
  retries: 0,                       // flaky is broken; fix it
  forbidOnly: !!process.env.CI,
  reporter: [["list"], ["html", { outputFolder: ".e2e/report", open: "never" }]],
  projects: [
    { name: "flows", testIgnore: /settings\.spec/ },
    // global settings change for everyone: run alone, after the rest
    { name: "settings", testMatch: /settings\.spec/, dependencies: ["flows"], workers: 1 },
  ],
  use: { ...devices["Desktop Chrome"], actionTimeout: 12_000 },
  webServer: { command: "bun --env-file=/dev/null e2e/support/stack.ts", url: "http://localhost:8191", reuseExistingServer: false },
});
```

## Fixtures (`fixtures.ts`)

- `makeWorld()`: each test gets its own city/tenant, catalogue item, customer, workers, admin. Tests never share rows, so they run in parallel.
- `open(app, { session, path, phone })`: a browser context signed in the way the real app is (HttpOnly cookie for web, profile only in storage), phone or desktop viewport.
- Shortcuts that skip screens that aren't the point: `bookByApi`, `accept`, `finish`.
- `see(page, text)`, `row(page, text)`, `amount(page, figure)` helpers built on accessible queries.
- **Auto-fail**: any page error, any API 5xx, any CSP violation fails the test, whatever it was checking.

## Writing tests

- Find things as a screen reader does: `getByRole`, `getByLabel`, visible text. **No CSS selectors, no test ids, no positions.** If something can't be found that way, fix its accessibility in the app.
- Name tests as user outcomes: `"customer reschedules; the job returns to the pool and the partner gets the fee back"`.
- Interaction tests use two or three apps at once (customer books → partner sees the lead → admin sees it) and assert what each person sees.
- Time-based rules (expiry, reminders, holds) move the clock through the control server instead of waiting.
- Payments: gateway returns through mock gateways, including a forged success URL that must not show success.

## Quality spec (always present)

- **axe** (wcag2a/aa, wcag21a/aa) on **every screen** of every app; serious or critical violations fail.
- Slow network (throttled) still works and shows loading states.
- Small phones (320 px), second language, dark mode.
- Keep one table in `e2e/README.md`: file → what it covers.

## Phone flows (Maestro)

- One YAML flow per web test in `e2e/maestro/<role>/`, header comment naming the web test it mirrors.
- `coverage.ts` fails when a web test has no flow (or a written reason) or a flow points to a deleted test. Run in CI.
- Same rule: tap by visible text or accessibility label. Flows make their own world through the control server.
- Tags (`smoke`, `payments`, `alone`) for subsets. Run against release builds pointed at the test API (`adb reverse`).
- Record which device/OS they last passed on, with the date. Say plainly when iOS or real devices haven't been run.

## One command

`bun run flow [names] [--phone] [--role x] [--tag smoke] [--no-video]` runs either runner. Every test is recorded: a video per app with the test name and role on top, and a side-by-side when several apps are involved (ffmpeg). Videos and traces upload as CI artifacts on failure.

## API layer specifics

- Test DB name must end in `_test`. Each test builds its own data with factories.
- `access.test.ts` walks every OpenAPI path: public list is explicit, fake tokens get 401, other roles get 403.
- Races get parallel tests (`Promise.all` of the same request) for money, codes and limits.

## CI

A dedicated `e2e` job: Postgres service on the e2e port, `bun install --frozen-lockfile`, Maestro coverage check, `playwright install --with-deps chromium`, `bun run e2e`, upload `.e2e/report` and `.e2e/results` on failure.

## Before saying done

Run the e2e tests that cover what changed (`bun run flow <name>`), then the full suite. Report the counts and anything not run (phone flows, iOS) honestly.
