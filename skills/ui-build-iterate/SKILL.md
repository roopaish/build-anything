---
name: ui-build-iterate
description: Build any user interface and iterate on it with evidence - set a direction (product, character, world, moments, signature), define tokens and shared primitives, build screen by screen, shoot before/after screenshots in light and dark at phone and desktop sizes, compare against real references, and loop through critique until 10/10. Use whenever building, restyling or reviewing screens, for web, Expo or desktop.
---

# Build UI, then iterate

UI is never "done" on the first pass. It's built from tokens and shared primitives, photographed, criticised section by section, fixed and photographed again until it scores 10/10 (`critique-loop`). Run `unslop` before calling any UI finished.

## 1. Direction before pixels

Write five lines at the top of `docs/critique/<app>.md`:

- **Product**: what it does, in one sentence a user would say.
- **Character**: three adjectives ("dependable, neighbourly, quick").
- **World**: where it lives visually ("Kathmandu homes in daylight: pine green brand, real photos of the work, 3D category renders").
- **Moments**: the two or three places that deserve extra care (first screen, the confirmation, a returning user's next visit).
- **Signature**: one detail that is yours and repeats ("arrival time with a small clock").

Pick the brand colour for a reason ("pine, not purple, because the payment partner's button sits next to ours"). Write the reason in the theme file.

## 2. References

Collect 5–10 real, current references (Dribbble, Pinterest, Mobbin, live competitor apps, Material 3 and iOS guidelines) and note what each one contributes, with links. Also note what you considered and left out, and why ("floating tab bar left out: covers content, three tabs read better docked").

## 3. Tokens and primitives

- One theme file: palette (light **and** dark from day one: paper, surface, sunken, line, ink, inkMuted, inkFaint, accent + pressed/soft/line, onAccent, warning, danger, success, info, scrim), spacing on a 4 px grid, radii, type scale, motion durations and curves.
- Shared primitives before screens: layout (`Stack`, `Row`), `Text` variants, `Button` (primary/secondary/destructive/neutral-disabled), `Field` with focus/error/prefix, `Card`, `Badge`, `Chip`, `Sheet`, `Toast`, `EmptyState` (glyph in a soft circle + next step), `ErrorState`, `Skeleton` that matches the real layout, `RemoteImage` with a placeholder glyph.
- Screens use tokens and primitives only. A raw hex or one-off margin in a screen is a bug.

## 4. Build a screen

- Real data shapes, including the worst case (long names, missing photos, zero items, huge numbers, a second language): use `break-ui`.
- Every state: loading (skeleton), empty (with a next step), error (with retry), partial, success, signed out.
- Hierarchy: one strongest thing per screen; section titles smaller than the page title; space instead of grey bands and borders.
- Touch targets ≥ 44 pt; one primary action; destructive actions look destructive.
- Accessible names match visible text; decorative images hidden from screen readers; contrast passes WCAG AA in both themes.
- Copy in sentence case, plain words, units consistent ("44 min" everywhere), prices never split from their currency, singular/plural right ("1 result").
- Motion only where it explains something, under 300 ms for feedback. **Web animates with CSS** (transitions and keyframes). **Native animates with Reanimated.** In Expo apps that share code with web, each motion primitive has a native Reanimated file and a CSS `.web.tsx` twin behind one API, because Reanimated doesn't work well on web (`expo-app`, "Motion: one API, two twins"). Skills: `animate`, `animate-expo`.

## 5. Photograph it

A script (`docs/critique/shoot.ts`, Playwright) that signs in with a dev code, then shoots named paths:

```
bun docs/critique/shoot.ts docs/critique/before home=/ service=/service/x@full search=/search
```

- Phone 390×844 @2x and desktop 1440×900; light and dark; `@full` for full-page; `@scroll:600`, `@tap:Menu` for states.
- `before/` and `after/` folders; a compare script makes side-by-side sheets (`compare-home-light.png`) for the critique doc.
- Native: screenshots from the emulator/simulator or Maestro `takeScreenshot` for anything web can't show (keyboard, sheets, safe areas).

## 6. Critique and fix

Score each section of each screen with the UI rubric in `critique-loop` (hierarchy, clarity, touch and accessibility, consistency, modern craft, dark mode). For each section write: before score, what's wrong (specific: "the ETA is the biggest text but doesn't say what arrives"), what changed, after score, and the image. Fix shared primitives first: one fix improves every screen.

Then an **independent reviewer** that sees only the screenshots scores it; iterate until it finds nothing to flag (`critique-loop`).

## 7. Keep it from regressing

- E2E tests find elements by role and label, so a redesign that keeps its labels keeps its tests; tests that break show which labels changed.
- axe runs on every screen in e2e.
- Commit per section ("UI critique: checkout"), with before/after images in the doc.
