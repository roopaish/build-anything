---
name: web-app
description: Build a web-only app with React and Vite as a client-rendered SPA by default, adding prerendering or server rendering only to the specific pages that need search ranking or fast first paint for signed-out visitors. Covers routing, data with generated TanStack Query hooks, tokens and accessible primitives, cookie sessions, CSP-friendly builds, and how to add SSR to one route without turning the whole app into an SSR app. Use when the app runs only in browsers (no phone app).
---

# Web apps: React + Vite

If the app must also ship to phones, use `expo-app` instead (its web output covers the browser). This skill is for browser-only apps: dashboards, internal tools, SaaS, admin panels that share nothing with a phone app.

Check installed versions of Vite, React and the router first and read their current docs; don't write config from memory.

## Default: SPA

```
apps/web/
  index.html
  vite.config.ts
  src/
    main.tsx          createRoot, providers (QueryClient, router, theme, toasts)
    routes/           one file per route (file-based routing)
    components/       app components
    ui/               tokens.css + primitives (or @repo/ui-web in a monorepo)
    lib/              pure logic with tests next to it
```

- **Router**: TanStack Router (type-safe params and search, file routes through its Vite plugin) paired with TanStack Query. React Router is fine when the team knows it; don't mix.
- **Data**: the generated hooks from `packages/api` (see `api`). No hand-written fetch calls for API endpoints. Mutations invalidate by URL-shaped query keys.
- **Sessions**: HttpOnly cookie per role set by the API, custom `X-Session` header, `credentials: "include"`. No tokens in `localStorage` (see `security`).
- **Forms**: validate with the same zod schema the API uses; show the API's `message` for server errors next to the field from `issues[].path`.
- **Styling**: one `tokens.css` with CSS variables for colour (light + dark, with a `data-theme` override), spacing, radii, type, motion. Components use variables, never raw hex. CSS modules or plain CSS per component; Tailwind only if the project already uses it.
- **Motion is CSS**: transitions and keyframes, with durations and curves as tokens in `tokens.css`, and `prefers-reduced-motion` respected. Reach for a JS library only for gestures or layout animations CSS can't do (see `animate`, `animation-performance`).
- **Complex widgets** (dialog, menu, combobox, tabs, tooltip) come from a headless accessible library (Base UI or Radix); style them with your tokens.
- **Build output** works under a strict CSP: no inline scripts, no `eval`, fonts self-hosted, hashed assets cached `immutable`, `index.html` `no-cache`, missing assets 404 (see `docker`).

## When a page needs more than an SPA

Decide per page, not per app:

| The page | Do |
| --- | --- |
| Signed-in only (dashboard, settings, admin) | SPA. Never SSR. |
| Public and the same for everyone (pricing, docs, about, legal) | **Prerender at build time** to static HTML, hydrate on load. Or make it part of the static `landing-page` site and keep the app pure SPA. |
| Public, must rank, content changes per URL (listing, profile, product, article) | **SSR that route only.** |
| Public, interactive, no SEO need (a shared tool) | SPA. |

Most apps need no SSR: put marketing pages on the static site and keep the app an SPA.

### Prerendering a few routes

At build time, render the listed routes to HTML with React's static rendering API (`react-dom/static` `prerender` in React 19; check the docs), write `dist/<route>/index.html`, and hydrate with `hydrateRoot` on the client. Keep the list in one file (`prerender.ts`) so it's obvious which pages are static.

### SSR for specific routes

Keep the SPA and add a small server that renders only the routes that need it:

1. `src/entry-client.tsx` hydrates (`hydrateRoot`) when the server sent markup, else `createRoot`.
2. `src/entry-server.tsx` exports `render(url, data)` that returns HTML for the SSR routes only (React 19 streaming: `renderToReadableStream`).
3. A Hono server (Bun) in front:
   - routes in `SSR_ROUTES` → fetch their data on the server (same API, same zod types), call `render`, inject the HTML and the dehydrated query state into the built `index.html`, set cache headers;
   - everything else → the plain SPA `index.html`.
4. Dev: Vite in middleware mode with `ssrLoadModule` for the server entry. Build: `vite build` for the client and `vite build --ssr src/entry-server.tsx` for the server (follow the current Vite SSR guide).
5. CSP still applies: no inline scripts. Pass state in a `<script type="application/json" id="state">` and read it on the client.

If more than a handful of routes need SSR, or you need per-route SSR/SPA/HTML-only switches, use a Vite framework that does it per page (Vike's per-page `ssr` setting, or React Router's framework mode) instead of growing your own server. Read its current docs first.

### SEO checklist for the pages that need it
Unique `<title>` and description, canonical URL, Open Graph image (1200×630) and alt, structured data where it fits, sitemap and robots, real `<a href>` links, content in the HTML (not only after JS), fast LCP (see the performance rubric in `critique-loop`).

## Tests

- Unit: pure logic with `bun test` or Vitest (stay with one per repo).
- E2E: Playwright against the **production build** served the way production serves it (same CSP), with axe on every screen, slow network, small viewport and dark mode (see `e2e`).
- For SSR routes: a test that fetches the raw HTML (no JS) and finds the content, and one that checks hydration doesn't throw (fail on page errors).

## Done means

`bun run typecheck`, lint, unit tests, `vite build`, e2e green, and the `critique-loop` UI and performance scores at 10.
