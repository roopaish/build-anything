---
name: security
description: The security model every project starts with and the checklist the security critique scores against - sign-in codes and sessions, per-role HttpOnly cookies on web and secure storage on native, CSRF, authorisation on every route with owner-scoped lookups, rate limits that key IPv6 by /64, server-computed money and gateway confirmation, uploads, browser headers and CSP, production config refusal, containers and backups. Each item names the test that fails if it breaks. Use from the first endpoint, and for every security review or re-audit.
---

# Security

Security is built in from the first endpoint, written down in `docs/SECURITY.md` ("what protects what, so a change doesn't quietly undo it"), and every claim there names the test that fails if it breaks. Then it's re-audited in rounds until the score is 10/10 (`critique-loop`).

## Checklist (each line: build it, test it, document it)

### Sign-in and sessions
- [ ] One-time codes: 6 digits, stored hashed, ~5 tries per code, expire in minutes, work once even when submitted twice at the same moment.
- [ ] Code requests limited per identifier, per IP and globally (so a flood can't run up the SMS bill). Wrong guesses capped per identifier from one network and per network across identifiers (no lock-out of the owner, no spraying).
- [ ] The answer looks the same whether or not the account exists (no enumeration). Privileged codes only go to privileged accounts.
- [ ] Admins need a second factor (TOTP, replay-protected, ±1 step drift), shorter sessions (e.g. 12 h). Enrolling a second factor needs more than SMS access (one-time setup code from an owner). Production refuses to make 2FA optional.
- [ ] Session tokens: 256-bit random, stored as SHA-256 hashes, revoked on sign-out (server row deleted, cookie cleared). Deleted or blocked accounts can't sign in or use old sessions.
- [ ] **Native**: `Authorization: Bearer`, token in the platform keystore (SecureStore, this-device-only).
- [ ] **Web**: the page never sees a token. The API sets an HttpOnly, `SameSite=Strict`, `Secure`, `Path=/api` cookie **per role** (`app_<role>`), honoured only with a custom header (`X-Session: <role>`) and only from that role's own origin. The custom header forces a CORS preflight; with the Origin check that is the CSRF defence. App hosts and the API host share one registrable domain.

### Authorisation
- [ ] Every route declares its role; an `access.test.ts` walks every OpenAPI path and fails on unlisted public routes, routes that accept a fake token, and cross-role access.
- [ ] Data is looked up together with its owner. "Not yours" is 404, same as missing.
- [ ] Admin sub-roles by whole path segment; sensitive actions (refunds, settings, team) limited to the roles that need them; admin reads of private data are audit-logged.
- [ ] Guessable short codes (e.g. 4-digit job start codes) have attempt caps that survive resets (handing a job back can't reset the counter).
- [ ] Location and personal data shown at the least precision the job needs (whole km before acceptance, exact address after).
- [ ] Claims that move money rely on something the claimant can't fake alone, or the money is held for a dispute window.

### Money
- [ ] Prices, coupons, wallet use and tips computed on the server; every client-sent amount bounded in zod.
- [ ] Paid only after the gateway's server confirms it with the amount checked. Return URLs allowlisted. Apps show results from `GET /payments/{id}`, never from the URL they were opened with.
- [ ] Ledger, row locks, one lock order (see `postgres`). Parallel-request tests for double spends.

### Input, files, limits
- [ ] zod bounds on everything (see `zod-contracts`); URLs http(s) only.
- [ ] Uploads: re-encoded (e.g. sharp), metadata/GPS stripped, megapixel cap, per-account concurrency and daily caps, fake images refused. Private files served only to owner and permitted admins; clients may attach only their own uploads.
- [ ] Rate limits on every signed-out endpoint (analytics, crash reports, geocoding with a daily paid-call cap). IPv6 keyed by /64. `X-Forwarded-For` trusted only behind your own proxy.
- [ ] Request body size capped at the server and the proxy. Log paths, not query strings.

### Browser
- [ ] Strict CSP on apps (no inline scripts, every third-party origin listed), `frame-ancestors 'none'`, HSTS with subdomains, `nosniff`, Permissions-Policy.
- [ ] API JSON responses: `default-src 'none'`. Server-rendered pages: per-response nonce for the one script they need; `form-action` covers redirect targets.
- [ ] Release bundles refuse a non-https API address outside loopback.
- [ ] Images loaded with credentials kept in memory, not the disk cache. Screens showing ID documents block screenshots/recording where the OS allows.

### Operations
- [ ] Production refuses to start with sandbox keys, mock payments, console SMS, dev database passwords or non-https origins (`env.ts`), and there's a test for it.
- [ ] Containers non-root, read-only, no capabilities, database on an internal network (see `docker`).
- [ ] Backups encrypted; never copied off-server unencrypted; restore drill works.
- [ ] Alerts (webhook) for server errors, stuck payments, database size.
- [ ] Secrets never in the repo for anything shared; `.env.example` has every key. If env files are committed by choice, say so in SECURITY.md and rotate before sharing.

## `docs/SECURITY.md` shape

Sections: Sessions, Who can do what, Money, Browser hardening, Operations, Known trade-offs. Each bullet: the rule, where it lives (`routes/auth.ts`, `lib/auth.ts`), the test (`auth.test.ts` "web sessions in an HttpOnly cookie"). Known trade-offs are honest: "rate limits live in memory, fine for one container".

## Re-audits

Run the audit as rounds, each its own commit ("Security: second re-audit fixes"):

1. Fresh reviewer (subagent, or `/security-review`) with the code and `SECURITY.md`, told to attack: IDOR, role escape, races on money, replay, enumeration, SSRF in webhooks/geocoding, upload abuse, CSP gaps, config that can ship insecure.
2. Every finding → fix + test + SECURITY.md line, or a documented trade-off.
3. Score with the security rubric in `critique-loop`. Repeat until a round finds nothing new.
