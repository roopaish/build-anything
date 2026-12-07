---
name: expo-app
description: Build cross-platform iOS, Android and web apps from one codebase with Expo and Expo Router inside a Bun monorepo - versioned docs first, shared UI tokens and primitives, shared session/sign-in, generated API hooks, secure token storage on device and HttpOnly cookies on web, release guards, app links, forced updates, EAS build profiles, and Maestro flows mirroring the web e2e tests. Use when building or changing a phone app or a web app that must also ship to phones.
---

# Expo apps

One Expo codebase serves iOS, Android and web. Several apps (customer, partner, admin) share `packages/ui`, `packages/shared` and `packages/api`.

## Before writing any Expo code

Expo breaks APIs every SDK. Never trust memory:

1. Read the `expo` major in the app's `package.json`.
2. Fetch `https://docs.expo.dev/versions/v<major>.0.0/` for the modules you touch, and `https://docs.expo.dev/llms.txt` for everything else.
3. Install with `bunx expo install <pkg>` (SDK-compatible versions), never `bun add`. `bunx expo install --fix` and `bunx expo-doctor` before calling it done.
4. Native modules need a development build (`bunx expo run:android|ios` or `bunx eas-cli build --profile development`); Expo Go only has bundled modules.
5. `ios/` and `android/` are generated (CNG). Never edit them; configure through `app.json`, `app.config.js` and config plugins.

## App layout

```
apps/customer/
  app.json            static config: ids, icons, splash (light + dark), plugins, permission strings
  app.config.js       dynamic config from env: EAS project id, associated domains, guards
  eas.json            development / preview (internal APK) / production (autoIncrement) profiles, one channel each
  src/app/            routes only: _layout.tsx, (tabs)/, booking/[id]/index.tsx ...
  src/components/     app-only components
  src/lib/            app-only state (cart, city) with tests next to them
```

- Routes live in `src/app/`; nothing else does. `_layout.tsx` wraps everything in `AppProviders role="customer"` from `@repo/shared` (query client, session, theme, fonts, toasts, error boundary, update gate).
- `export const unstable_settings = { anchor: "(tabs)" }` (check the current name in the docs) so a deep-linked page keeps the tabs underneath and Back always works.
- One `SCREENS` map gives each route its title and its logical parent for the web/desktop shell.
- Platform-specific files with `.web.tsx` when web needs a different implementation (sign-in buttons, skeleton, switches). Keep the export the same.
- Web output `single` (SPA) served by Caddy; desktop-width web gets a sidebar shell, phones get tabs.

## Shared packages

- **`@repo/ui`**: `theme.ts` (palette light + dark, spacing scale, radii, type scale), primitives (`Stack`, `Row`, `Text`, `Button`, `Field`, `Card`, `Badge`, `Sheet`, `Toast`, `EmptyState`, `Skeleton`, `RemoteImage`), motion tokens (`ms = { press: 120, state: 160, enter: 200, move: 220, sheet: 300 }`, shared easing curves). Read colours while rendering, never copy them at module level, so a scheme switch (remount) updates everything.
- **`@repo/shared`**: session provider per role, OTP sign-in screen, API base URL resolution, formatters (currency, dates, time zone), i18n, analytics, push registration, live updates (SSE), error reporting, screens every app has (account, notifications, chat, support, policies).
- **`@repo/api`**: generated TanStack Query hooks (see `api`). `staleTime` ~30 s; retry only network errors and 5xx, twice.

## Sessions and storage

- Native: bearer token in SecureStore with `AFTER_FIRST_UNLOCK_THIS_DEVICE_ONLY` (never synced or restored to another phone). Replace items rather than update them when tightening access.
- Web: no token in JS. The API keeps an HttpOnly cookie per role; storage holds only the profile (see `security`).
- 401 anywhere → sign out locally.
- Sign-out revokes the session on the server too.

## Release guards

- `app.config.js` throws when a production EAS build has no `https://` API URL.
- At runtime, release bundles refuse a non-https API URL outside loopback (`assertSecure`).
- `UpdateGate`: the API's `/config` returns minimum versions per app; older native builds show a "Time to update" screen with the store link. Web is always current.
- Over-the-air updates through `expo-updates` with one channel per EAS profile.
- App links: associated domains (iOS) and verified intent filters (Android) from the web app's host; the proxy serves `/.well-known/apple-app-site-association` and `assetlinks.json`.

## Building screens

Follow `ui-build-iterate`. Expo-specific:

- Every interactive element has a role and an accessible name that matches its visible text (WCAG 2.5.3); e2e tests find it that way on web (Playwright) and on device (Maestro).
- `expo-image` for remote images (with a placeholder glyph for missing photos), `lucide-react-native` icons, fonts through `@expo-google-fonts/*`, `expo-haptics` on meaningful presses.
- Keyboard: test that fields and sheets stay above the keyboard on Android edge-to-edge.
- Motion: Reanimated on native, CSS on web, behind one API (see "Motion: one API, two twins" below).
- Small phones (320 px wide), large text, dark mode and a second language are part of the screen, not a later pass.

## Motion: one API, two twins

**Use Reanimated on native and CSS on web.** Reanimated (its worklet API, which came in v2; v4 at the time of writing) runs animations off the JS thread on iOS and Android. It doesn't work well on web, so every motion primitive gets a CSS twin there.

```
packages/ui/src/motion/
  tokens.ts      durations and curves used by both twins: ms = { press: 120, state: 160, enter: 200, move: 220, sheet: 300 }, ease = { out, inOut, sheet }
  core.tsx       native: Reanimated (useSharedValue, withTiming/withSpring, entering/exiting, layout transitions) + Gesture Handler + haptics
  core.web.tsx   web: plain CSS transitions and keyframes, no Reanimated import at all
  index.tsx      re-exports; Metro picks core.web.tsx on web
```

- **Both files export the same names and props** (`MView`, `MPressable`, `Press`, `useTransition(props, duration, curve)`, `Appear`, `Collapse`...). Screens import from `@repo/ui` and never touch Reanimated or CSS directly.
- **On web**, `useTransition` returns `transitionProperty` / `transitionDuration` / `transitionTimingFunction: cubic-bezier(...)`. Entrances and exits are `animationKeyframes` in a `StyleSheet`. Curves are built from the same `ease` tokens, so web and native feel the same.
- **On native**, the same curves go through `Easing.bezier(...)`. Use springs for gestures and interruptible motion.
- **Reduced motion is respected on both**: `useReducedMotion()` on native, `prefers-reduced-motion` on web. Under reduced motion, movement (transform, height) is dropped and fades stay.
- **Add the twin with the primitive.** A new primitive without its web twin isn't done. Check it in the web build and on a device.
- Animate only transform and opacity (and colour) where you can. Keep feedback under 300 ms. The `animate-expo` skill covers native details, and `animate` / `animation-performance` cover web details.

## Testing

- Web: Playwright drives the exported web build (`e2e`).
- Native: a Maestro flow per web test in `e2e/maestro/<role>/`, finding elements by visible text and labels. A coverage script fails when a web test has no flow (or a written reason) or a flow's web test is gone.
- Unit tests for pure app logic (`cart-rules.test.ts`) with `bun test`.
- Before done: `bunx expo lint`, `bun run typecheck`, `bunx expo-doctor`, web export builds, e2e passes. Say plainly if it hasn't run on a real device or on iOS.

## Shipping

`bunx eas-cli build --profile production`, `bunx eas-cli submit`, `bunx eas-cli update --channel production`. `appVersionSource: "remote"` with `autoIncrement`. Store reviewers get fixed sign-in codes through an env allowlist (never admin).
