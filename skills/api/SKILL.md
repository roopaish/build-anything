---
name: api
description: Build an HTTP API with Bun, Hono and @hono/zod-openapi, using shared zod schemas, one error shape, role checks on every route, owner-scoped queries, request ids, graceful shutdown, and an OpenAPI document that generates typed TanStack Query hooks for the clients. Use when adding or changing endpoints, auth on routes, or the generated client.
---

# API

Bun + Hono + `@hono/zod-openapi`. Every route is declared with `createRoute`, so validation, docs and the generated client all come from the same zod schemas. Read the installed versions first; Hono and zod-openapi move.

## Files (in `apps/api/src`)

```
index.ts      Bun.serve, background jobs, graceful shutdown
app.ts        middleware order, route mounting, /health, OpenAPI doc (dev only)
env.ts        zod-validated settings (see zod-contracts)
db/           schema.ts, client.ts, migrate.ts, seed.ts
lib/          http.ts, auth.ts, rate.ts, log.ts, and one file per domain rule (fees, payments, slots...)
routes/       one router per area: auth, customer, partner, admin, money...
scripts/      export-openapi.ts, smoke.ts
test/         bun test, setup.ts (throwaway DB), helpers.ts (factories)
```

Routes are thin: parse, check, call `lib/`, serialise. Business rules live in `lib/` so tests and other routes can call them.

## `lib/http.ts`

```ts
export class ApiError extends HTTPException {
  constructor(status: 400 | 401 | 403 | 404 | 409 | 422 | 429, message: string, readonly issues?: { path: string; message: string }[]) {
    super(status, { message });
  }
}
export const notFound = (what: string) => new ApiError(404, `${what} not found`);

/** A router whose validation failures come back as our Error shape. */
export const router = () => new OpenAPIHono<{ Variables: AuthVars }>({
  defaultHook: (result, c) => {
    if (!result.success) {
      const issues = result.error.issues.map((i) => ({ path: i.path.join("."), message: i.message }));
      return c.json({ message: issues[0]?.message ?? "Invalid request", issues }, 400);
    }
  },
});
export const json = (schema, description = "OK") => ({ description, content: { "application/json": { schema } } });
export const body = (schema) => ({ required: true, content: { "application/json": { schema } } });
export const errors = { 400: err("Invalid request"), 401: err("Not signed in"), 403: err("Not allowed"), 404: err("Not found"), 409: err("Conflict"), 429: err("Too many requests") };
```

An `app.onError` turns `ApiError` into `{ message, issues }` with its status, and anything else into a 500 with a request id (reported to the error tracker, never leaking the stack).

## A route

```ts
const auth = { security: bearer, middleware: [requireAuth("customer")] };

export const customer = router().openapi(
  createRoute({
    method: "post", path: "/bookings/{id}/cancel", tags: ["Bookings"], ...auth,
    request: { params: IdParamSchema, body: body(CancelBookingSchema) },
    responses: { 200: json(BookingSchema), ...errors },
  }),
  async (c) => {
    const { id } = c.req.valid("param");
    const booking = await ownBooking(c.get("user").id, id); // 404 if missing OR not theirs
    return c.json(await cancelWithRefund(booking, c.req.valid("json")), 200);
  },
);
```

Rules:

- **Every route declares its auth** (`requireAuth(role)`) or is on the explicit public list in `access.test.ts`. That test walks every path in the OpenAPI file: unlisted public routes, routes that accept a fake token, and routes another role can reach all fail it.
- **Look data up together with its owner** (`where id = ? and customerId = ?`). "Not yours" answers 404, the same as "missing", so ids can't be probed.
- **State changes run in a transaction that locks the row** they read (`for update`); see `postgres`.
- **Admin sub-roles** match whole path segments (`finance` may `/admin/payments/*`, `support` may `/admin/tickets/*`). Owner-only areas aren't listed for anyone else.
- **Never trust client amounts.** The body names what to buy; the server prices it.
- **Paths are nouns, verbs are actions on them**: `POST /bookings/{id}/cancel`, `POST /bookings/{id}/reschedule`. Lists take `skip`/`take` and return `{ items, total }`.

## `app.ts` middleware order

1. Request id (keep a well-formed `X-Request-Id` from the proxy, else a UUID), return it as a header, log method, **path only** (query strings can hold tickets), status, ms, user id.
2. CORS on `/api/*`: explicit origin list from env, `credentials: true` only for those origins, allowed headers `Authorization, Content-Type, X-Session`.
3. JSON responses get `Content-Security-Policy: default-src 'none'; frame-ancestors 'none'`.
4. `secureHeaders()` (X-Frame-Options DENY, strict referrer).
5. Rate limits: everything per IP, a tighter one on `/api/auth/*`.
6. Routers under `/api`.
7. `/health` checks the database and returns 200 or 503.
8. OpenAPI 3.1 at `/swagger.json` and Scalar at `/docs`, **dev only**. Production doesn't publish the map.

## `index.ts`

```ts
const server = Bun.serve({ port: env.PORT, fetch: app.fetch, idleTimeout: 60, maxRequestBodySize: 6 * 1024 * 1024 });
for (const signal of ["SIGTERM", "SIGINT"] as const) process.on(signal, async () => {
  await Promise.race([Promise.all([server.stop(), stopBackgroundJobs()]), Bun.sleep(8000)]);
  await sql.close({ timeout: 2 }).catch(() => {});
  process.exit(0);
});
```

`idleTimeout` sits above any SSE heartbeat. Background work (expiring unpaid orders, retries) is one sweeper loop that runs outside request transactions, one at a time.

## Generated client

1. `apps/api/scripts/export-openapi.ts` writes `packages/api/openapi.json` from `app.getOpenAPI31Document(...)`.
2. `packages/api` runs `@openapi-codegen/cli` with the TypeScript + react-query plugin into `src/queries/`.
3. `fetcher.ts`, `context.ts`, `utils.ts` there are hand-written and kept by the generator. The fetcher adds `Authorization: Bearer` (native) or `X-Session: <role>` + `credentials: "include"` (web cookie sessions), calls `onUnauthorized` on 401, and turns network failure into a readable message ("Can't reach the server. Check your connection.").
4. Query keys follow the URL path, so invalidating `["api", "bookings"]` refreshes every booking query.
5. `bun run api:gen` after any route or schema change. CI fails if the committed client differs from a fresh generation.

## Realtime

Server-sent events for live updates (one stream per signed-in user, capped per user, short-lived stream tickets instead of tokens in the URL), heartbeat every 20s. In-memory streams and timers mean **one API container**; write that down as a known limit and move to Postgres LISTEN/NOTIFY or Redis before scaling out.

## Tests (`bun test` in `apps/api/test`)

- `setup.ts` creates and migrates a database whose name **must end in `_test`** (refuse otherwise), sets mock payments, fixed fake keys, raised rate limits.
- `helpers.ts`: `call(method, path, token, body)` uses `app.request` (no server needed); factories `makeService`, `makeCustomer`, `makePartner`, `makeAdmin`, `world()` give each test its own data so tests run in parallel.
- Name tests as sentences about behaviour: `"a code works once, also when used twice at the same moment"`. Race conditions get tests that fire requests in parallel.
- `scripts/smoke.ts` walks the main lifecycle against a running API (CI runs it).
