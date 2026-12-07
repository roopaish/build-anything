---
name: zod-contracts
description: Write the shared zod schemas that are the single source of truth for API requests and responses, OpenAPI components, client types, form validation and environment settings. Covers naming, .meta ids, PATCH schemas that don't overwrite defaults, bounds on every client-sent value, canonicalising input, and validating env at startup. Use before writing any endpoint, form or config.
---

# Zod contracts

Shapes are written once, in `packages/zod`, before any endpoint or screen uses them. The API validates with them, OpenAPI is generated from them, the client types are generated from that, and forms reuse them. Check the zod major in the lockfile; this guide is zod 4.

## File layout

One file per domain (`auth.ts`, `booking.ts`, `money.ts`, `common.ts`...) and an `index.ts` that re-exports everything. Tests in `schemas.test.ts` with `bun test`.

## Naming

- `XSchema` for the response shape, `CreateXSchema` / `UpdateXSchema` for request bodies, `XQuerySchema` for query strings, `XPageSchema` for `{ items, total }`.
- Every schema the API exposes gets `.meta({ id: "X" })`. That id becomes the OpenAPI component name and the generated type name (`Schemas.X`).
- Export the type next to it: `export type X = z.infer<typeof XSchema>;`

```ts
export const CreateAddressSchema = z
  .object({
    label: z.string().trim().min(1).max(40).default("Home"),
    line1: z.string().trim().min(3, "House / flat and street are required").max(200),
    lat: z.number().min(-90).max(90).nullable().optional(),
  })
  .meta({ id: "CreateAddress" });
```

## Rules

- **Every client-sent value has bounds.** Strings: `.trim()`, `.max()`. Numbers: `.int()`, `.min()`, `.max()`. Arrays: `.max()`. Amounts of money: min and max, always. Pagination: `take` capped (e.g. 1–100), `skip` ≥ 0. An unbounded field is a denial-of-service and a data-quality bug.
- **Messages are for humans.** `"Enter a 10-digit mobile number starting with 97 or 98"`, not `"Invalid"`. The API returns the first issue's message as the error, and forms show it as is.
- **Canonicalise on the way in.** Phone numbers, emails, codes: strip spaces, lower/upper-case, then store one form. Rate limits and uniqueness depend on it.

  ```ts
  export const PhoneSchema = z.string().trim()
    .transform((v) => v.replace(/[\s-]/g, ""))
    .pipe(z.string().regex(MOBILE_PATTERN, "Enter a valid mobile number"))
    .transform((v) => v.slice(-10));
  ```

- **URLs the apps will open are http(s) only**: `z.url({ protocol: /^https?$/ })`. Never `javascript:` or `data:`.
- **Query strings coerce**: `z.coerce.number().int()`. Bodies don't.
- **PATCH uses `patchOf`, not `.partial()`.** `.partial()` still fills `.default()` values, so a PATCH that leaves `label` out would reset it to "Home". `patchOf` unwraps defaults and makes every field optional:

  ```ts
  export function patchOf<S extends z.ZodRawShape>(schema: z.ZodObject<S>) {
    const shape = Object.fromEntries(Object.entries(schema.shape).map(([k, v]) =>
      [k, (v instanceof z.ZodDefault ? v.unwrap() : v).optional()]));
    return z.object(shape) as z.ZodObject<{ [K in keyof S]: z.ZodOptional<S[K]> }>;
  }
  ```

- **One error shape** for every failure: `{ message: string, issues?: { path, message }[] }` (`ErrorSchema`), plus `OkSchema = { ok: true }` for actions with nothing to return.
- **Describe what isn't obvious** with `.describe()` (shows in the API docs): `"null returns the booking to the pool"`.
- **Server-only fields are optional and documented**: `devCode: z.string().optional().describe("Returned only outside production")`.

## Environment settings

The API reads `process.env` in exactly one place, `env.ts`, through a zod schema parsed at startup. A bad or missing setting stops the process before it serves anything.

```ts
export const EnvSchema = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  PORT: z.coerce.number().int().positive().default(8080),
  DATABASE_URL: z.string().url(),
  CORS_ORIGINS: z.string().default("").transform((v) => v.split(",").map((s) => s.trim()).filter(Boolean)),
  TRUST_PROXY: z.enum(["true", "false"]).default("false").transform((v) => v === "true"),
}).superRefine((e, ctx) => {
  if (e.NODE_ENV !== "production") return;
  // Production refuses dev passwords, sandbox keys, mock payments, console SMS and non-https origins.
});
export const env = EnvSchema.parse(process.env);
```

Each setting gets a one-line comment saying what it does and what to keep it at in production. `.env.example` lists every key, grouped, with `TODO(owner)` where a human must fill it in.

## Tests

`schemas.test.ts` covers the tricky ones: canonical forms, `patchOf` leaving fields out, bounds at the edges, refusing `javascript:` URLs.
