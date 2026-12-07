---
name: postgres
description: Design and run Postgres with Drizzle ORM on Bun - schema conventions, enums, drizzle-kit migrations applied by a one-shot container, money as a ledger, row locks with a fixed lock order, safe seeds, throwaway test databases, connection pools, and encrypted backups with restore drills. Use when adding tables, changing schema, writing anything that moves money or must not race, or setting up backups.
---

# Postgres

Postgres everywhere, dev included (in Docker). No SQLite for dev: two databases means two sets of bugs. Drizzle ORM with the `bun-sql` driver, drizzle-kit for migrations. Check installed Drizzle versions first; its APIs change between minors.

## Client (`apps/api/src/db/client.ts`)

```ts
import { SQL } from "bun";
import { drizzle } from "drizzle-orm/bun-sql";
import * as schema from "./schema";
export const sql = new SQL(env.DATABASE_URL, { max: env.DB_POOL, connectionTimeout: 10, idleTimeout: 300 });
export const db = drizzle({ client: sql, schema });
export type Tx = Parameters<Parameters<typeof db.transaction>[0]>[0];
export const first = <T>(rows: T[]) => rows[0];      // select ... limit 1
export const only = <T>(rows: T[]) => rows[0] as T;  // insert/update ... returning()
```

## Schema conventions (`schema.ts`, one file until it hurts)

- `serial("id").primaryKey()`, snake_case columns, camelCase in TypeScript.
- Fixed sets are `pgEnum` (`booking_status`, `payment_method`), mirrored by a zod enum in `packages/zod`.
- Foreign keys always, with an explicit `onDelete` (`cascade` for owned children, `restrict` for money).
- Timestamps `timestamp(..., { withTimezone: true })`; store UTC, format in the user's zone at the edge.
- Indexes for every foreign key you filter on and every "list by owner" query. `uniqueIndex` for natural keys (phone, slug per city).
- Booleans with defaults (`active: boolean().notNull().default(true)`) instead of nullable flags.
- JSON (`jsonb`) only for data you never query inside; type it with `$type<...>()`.
- Comment columns whose meaning isn't obvious: `/** Hidden cities aren't listed to customers (e.g. before launch). */`

## Migrations

- `bun run db:generate` (drizzle-kit generate) after editing `schema.ts`; commit the SQL and the `meta/` snapshot. Read the generated SQL before committing: renames come out as drop + add.
- `src/db/migrate.ts` applies them. In production a **one-shot `migrate` container** runs it; the API starts only after it succeeds (`depends_on: condition: service_completed_successfully`).
- Destructive changes go in two releases: add the new column and write both → backfill → switch reads → drop the old one later.

## Money

- **Balances are a ledger**, never a mutable number: `ledger(userId, account, amount, reason, bookingId?, paymentId?)`. A balance is `sum(amount)`. Every movement has a human reason (`"Platform fee for B-1234"`).
- Amounts in the smallest unit you charge in, or a rounding helper used everywhere (`roundRs`).
- **Lock what you read before you change it**: `tx.select().from(bookings).where(eq(bookings.id, id)).for("update")`. Payouts, refunds and bookings all lock, so parallel requests can't spend the same money twice.
- **One lock order**, written in a comment where the locks live (e.g. booking, then partner). Different orders deadlock.
- Compute refunds from what was actually paid (sum the ledger for that booking), not from what should have been.
- A payment is paid only after the gateway's own server confirms it with the amount checked; late money (paid after expiry) goes to the wallet, once.

## Seeds

- `db:seed` loads demo data and demo accounts listed in the README.
- **It refuses when real records exist** (bookings, money) unless `--wipe` is passed.
- Test data that came from third parties is marked as such and replaced before launch.

## Test databases

- Integration tests use their own database whose name **must end in `_test`**; the setup refuses anything else, creates it if missing and migrates it fresh.
- E2E uses another database on another port (e.g. 5499), never the dev one.
- Each test makes its own rows through factories, so tests run in parallel without cleanup.

## Pools and limits

- Pool size from env (`DB_POOL`, default 20). Test that a burst of parallel requests (e.g. 30 bookings at once) doesn't starve the pool.
- Alert when the database passes a size (`DB_ALERT_GB`).
- Postgres binds to `127.0.0.1` locally and sits on an internal Docker network in production: no published port, no route out (see `docker`).

## Backups

- Nightly `pg_dump` (plus uploads archive) by a backup container, kept N days.
- **Encrypted before leaving the server**; the script refuses to copy off-server without a passphrase.
- A **restore drill** script restores the latest dump into a scratch database and checks row counts. Run it after setting up and on a schedule; a backup you haven't restored isn't a backup.
- The backup container's health check fails if the last backup is too old.
