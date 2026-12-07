---
name: desktop-app
description: Choose and build a desktop app (Windows, macOS, Linux). Picks between a native Rust app on GPUI (Zed's GPU-accelerated UI framework, the route Discord is taking with a shared Rust core across desktop, mobile and Wasm web), Tauri (web UI in the OS webview, Rust backend) and Electron (bundled Chromium), then covers project layout, the shared core, talking to the API, embedded web content, accessibility, testing, packaging, signing and updates. Use when anyone asks for a desktop app, or a product that must run on desktop and other platforms from shared logic.
---

# Desktop apps

## The reference architecture: a shared Rust core

Discord is rewriting its clients this way:

- **Desktop renders with GPUI**, the open-source, GPU-accelerated Rust UI framework built by the Zed editor team, instead of bundling Chromium (Electron) or wrapping the OS webview (Tauri).
- **iOS and Android move from React Native to native platform views** (SwiftUI/UIKit, Jetpack Compose), sharing **core logic written in Rust** with desktop.
- **Web keeps HTML rendering** but compiles the app-logic layer to **WebAssembly** instead of JavaScript.
- **Embedded web content on desktop** (videos, third-party activities) uses the **operating system's native webview**, only where needed.

What that buys: one implementation of state, networking, caching, encryption and business rules; native speed and memory on every platform; no Chromium per app. What it costs: Rust plus Swift plus Kotlin plus web skills, more build tooling, and a young UI framework on desktop. It suits long-lived, performance-critical, all-day apps (chat, editors, media, trading-style dashboards) with a team that can carry it.

## Decide first

Run `pick-stack` intake, then:

| Choose | When |
| --- | --- |
| **GPUI (native Rust)** | Performance and memory matter (huge lists, realtime, all-day use), native feel matters, the team can do Rust, horizon is years. Or desktop is part of a shared-Rust-core product like the one above. |
| **Tauri** | The UI is or will be web (React + Vite, possibly shared with a web app), you want small installers and low memory, the team is mostly TypeScript, and some Rust for OS access is fine. **Default for most new desktop apps.** |
| **Electron** | You need identical Chromium rendering everywhere, deep Node ecosystem use, or you're wrapping a large existing web app fast and size/memory don't matter. |

Hard checks before choosing GPUI:

- **Maturity**: GPUI is pre-1.0 and shaped by Zed's needs. Check the current crate version, its docs and examples, and the state of community component libraries (e.g. `gpui-component`) before committing. Expect to build widgets yourself.
- **Accessibility**: confirm current screen-reader support on each target OS. If the product needs it and GPUI doesn't deliver it yet, that alone can decide for Tauri. Our accessibility rubric still applies.
- **Platforms**: confirm the GPU backends for every OS you ship (Metal on macOS; check Windows and Linux status in the current release).

Score with the `pick-stack` matrix when it's close, and write the result in `docs/DECISIONS.md`.

## Layout: shared Rust core (GPUI route)

```
Cargo.toml                 workspace
crates/
  core/        domain model, state machine, sync, cache (SQLite via rusqlite/sqlx), crypto. No UI, no platform code.
  api/         typed client for the backend's OpenAPI (generated, e.g. progenitor, or serde types by hand), reqwest
  desktop/     GPUI app: windows, views, actions, keymap, theme; depends on core
  ffi/         UniFFI bindings exposing core to Swift and Kotlin
  wasm/        wasm-bindgen wrapper exposing core to the web app
apps/
  ios/         SwiftUI over ffi
  android/     Compose over ffi
  web/         React + Vite over wasm (see web-app)
server/        the usual Bun + Hono + Postgres API (see api), unchanged
```

Rules:

- **`core` owns state and rules; UIs own pixels.** A UI never calls the network directly; it sends intents to core and renders the state it publishes.
- **The API contract stays in zod/OpenAPI** on the server. Rust types are generated from the OpenAPI file; CI fails if they drift (same idea as `api`'s client check).
- One async runtime choice for core (tokio) and a clear boundary to GPUI's own executor; don't block the UI thread.
- Secrets in the OS keychain (`keyring` crate), never in plain files.
- Embedded web content (a video, a third-party page) uses the OS webview (`wry`: WKWebView, WebView2, WebKitGTK) in its own surface, sandboxed, with a narrow message bridge. Never load your own UI in it.

## Layout: Tauri

```
apps/desktop/
  src/            React + Vite UI (shares packages/ui-web, packages/api, packages/zod)
  src-tauri/      Rust: commands, plugins, capabilities, tauri.conf.json
```

- Capabilities/permissions minimal: expose only the commands the UI needs; strict CSP in `tauri.conf.json`.
- Business logic stays on the server or in TypeScript shared with the web app; Rust only for OS access (files, tray, notifications, global shortcuts).
- Use the official updater plugin with signed updates.

## Layout: Electron

`contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, a preload exposing a typed minimal bridge, strict CSP, no remote content in the main window, Electron Fuses locked down, auto-update signed.

## Desktop-specific design

- Keyboard first: every action has a shortcut and a command palette entry; focus is always visible.
- Native conventions per OS (menu bar on macOS, window controls, tray behaviour, file dialogs).
- Multiple windows and resizing down to a small minimum without breaking.
- Light and dark following the OS, plus a manual switch.
- Tokens come from the same palette as web and mobile (`ui-build-iterate`).

## Testing

- **Core**: plain Rust unit and integration tests, including a test server or recorded API responses; race tests for sync.
- **GPUI UI**: GPUI's test context (`#[gpui::test]`) to drive views and actions headlessly; screenshot tests for key views. Check the current testing docs.
- **Tauri**: Playwright against the web UI in a browser for flows, plus WebDriver (`tauri-driver`) for a smoke run of the real app.
- **Electron**: Playwright's Electron support drives the real app.
- E2E rules from `e2e` still apply: real API, throwaway database, find by accessible names, no retries.

## Shipping

- **macOS**: Developer ID signing + notarisation, universal binary (arm64 + x86_64), DMG.
- **Windows**: code-signing certificate, MSI/MSIX or NSIS installer.
- **Linux**: AppImage and/or Flatpak; deb/rpm if asked.
- **Updates**: signed, staged rollout, a minimum-version check against the API like `expo-app`'s update gate.
- GPUI route: packaging is your job (e.g. `cargo-packager` / `cargo-bundle`); Tauri and Electron have bundlers built in.
- CI builds all three OSes on their native runners; every installer is smoke-tested to launch.

## Done means

Core tests, UI tests and e2e green on every OS you ship; installers signed and launching; `critique-loop` scores at 10 for UI, accessibility, performance (cold start, idle memory, input latency, measured) and security.
