---
name: landing-page
description: Build marketing, help and legal pages as a fast static site (HTML, one CSS file, a little JS) that shares the app's design tokens, works in light and dark, passes axe, has complete SEO and social metadata, runs under a strict CSP, and is critiqued page by page to 10/10. Use for landing pages, product sites, "become a partner" pages, help, about, contact, terms, privacy and refund pages, and app-store support pages.
---

# Landing pages

Before designing, research similar landing pages on Pinterest and Dribbble in the browser (`ui-build-iterate`, step 2), and ask the user to sign in if a site blocks you.

Default: **plain static files**. No framework, no build step beyond filling in a few company details. It loads fast, has nothing to patch, and runs under the strictest CSP. Reach for a framework only when the site needs heavy motion or WebGL (then use the `awwwards` skill, which picks Next.js or Astro) or hundreds of generated pages (then Astro).

## Layout

```
apps/site/
  index.html, services.html, how-it-works.html, become-a-professional.html,
  help.html, about.html, contact.html, terms.html, privacy.html, refunds.html,
  delete-account.html (stores require it), 404.html
  styles.css      the only stylesheet
  theme.js        sets data-theme before paint (no flash); loaded in <head>
  site.js         small enhancements (menu, theme switch, app-store links), deferred
  config.js       values filled in at build (store links, support contact)
  icons.svg       one sprite, <use href="/icons.svg#name">
  fonts/          self-hosted woff/woff2 + licence
  favicon.svg, favicon.png, apple-touch-icon.png, icon-192/512.png, og.png (1200×630)
  site.webmanifest, robots.txt, sitemap.xml
```

A build script (`deploy/build-site.ts`) fills in company name, registration number, address, support phone/email/hours, record retention and the legal-review date from env, and **stops while any is empty**. Legal pages say "draft" until a lawyer's review date is set.

## Rules

- **Tokens match the app.** `styles.css` starts with `/* Colours match packages/ui/src/theme.ts. Change them there first. */` and the same palette as CSS variables.
- **Dark mode written twice, on purpose**: under `@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) {...} }` for the device setting, and `:root[data-theme="dark"] {...}` for a choice made on the page. `color-scheme: light dark`. `theme-color` meta for both.
- **Fonts**: self-hosted, `font-display: swap`, preload the two weights above the fold.
- **Accessibility**: skip link, one `h1`, headings in order, `<nav aria-label>`, real buttons, focus styles, the mobile menu as a native `popover` with `popovertarget` (no JS needed), images with alt text, decorative SVG `aria-hidden`.
- **Metadata on every page**: title, description, canonical, Open Graph (url, type, site name, title, description, image + size + alt), `twitter:card`, icons, manifest. Sitemap lists every page.
- **CSP-ready**: no inline scripts or styles, no third-party scripts. Served by Caddy with HSTS and `frame-ancestors 'none'`.
- **Responsive**: phone first; check 320, 390, 768, 1024, 1440 widths. `100svh` not `100vh`. No horizontal scroll.
- **Copy**: what you get, where, for how much, how you pay, in plain sentences. Every claim on the page is true of the product today ("Verified professionals" only if verification exists). No "revolutionary", no emoji labels, no gradient text.
- **One primary action** per page ("Book a service"), the same label everywhere, linking into the app.

## Design and iteration

1. Write the direction (product, character, world, moments, signature) as in `ui-build-iterate`.
2. Find 5–10 real references (Dribbble, Pinterest, live competitors) and note what each contributes.
3. Build the home page, header and footer first, then one page at a time.
4. Serve it locally (`bun deploy/serve-site.ts`), shoot every page at phone and desktop sizes in light and dark (`shoot.ts` with `APP=site`).
5. Run `unslop` on it, then `critique-loop` per page until 10/10; `jury` for an Awwwards-style score when the site must impress.
6. An axe script over every page (`axe-site.ts`) must report nothing serious; fix contrast and heading order it finds.
7. Lighthouse-style check: LCP under 2.5 s on a throttled phone, CLS under 0.1, total JS tiny.

One commit per page critiqued ("Site critique: How it works").
