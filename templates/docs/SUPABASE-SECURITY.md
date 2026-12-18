# Supabase security and architecture playbook

This project enables the `mknext` Supabase addon (`mknext add supabase`). Follow these rules on every schema change, Route Handler, Server Action, and Edge Function.

## 1. API keys and environment boundaries

- Use `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...`) for browser and cookie-scoped SSR clients.
- Use `SUPABASE_SECRET_KEY` (`sb_secret_...`) strictly inside `lib/supabase/admin.ts` (`import 'server-only'`).
- Never expose `SUPABASE_SECRET_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `DATABASE_URL`, or `SUPABASE_ACCESS_TOKEN` via `NEXT_PUBLIC_*` or `'use client'` files.
- Keep `lib/env.client.ts` and `lib/env.server.ts` separate and validate with Zod v4 at runtime boundaries.
- Never put `SUPABASE_PROJECT_ID` in `.env.local` if you run `supabase start` locally.

## 2. Session refresh and server auth verification

- `proxy.ts` refreshes auth cookies on every request and sets a per-request CSP nonce.
- Never call `supabase.auth.getSession()` in server code (`proxy.ts`, Server Components, Server Actions, Route Handlers). `getSession()` reads unverified cookies.
- Call `supabase.auth.getClaims()` for fast local asymmetric JWT verification or `supabase.auth.getUser()` when checking revoked sessions or banned users.
- Never rely on `proxy.ts` alone for authorization (defense-in-depth after CVE-2025-29927). Verify identity and permissions inside every Server Action, Route Handler, and Data Access Layer function.
- Never import `lib/supabase/admin.ts` inside `app/` routes or Server Actions. Keep admin queries isolated in verified webhook or background job modules.

## 3. PostgreSQL Row Level Security (RLS)

- Keep `supabase/migrations/00000000000000_prelude.sql` first so new tables, functions, and sequences in `public` deny access by default.
- Enable RLS (`alter table ... enable row level security`) on every exposed table in the same migration that creates the table.
- Scope every policy explicitly to `to authenticated` (or `to anon` only when intentionally public).
- Wrap auth helpers in scalar subqueries (`(select auth.uid())`, `(select auth.jwt())`) so PostgreSQL caches the value in an `InitPlan` instead of re-evaluating per row.
- Add btree indexes on columns referenced in RLS policies (`user_id`, `org_id`, `tenant_id`).
- Define `with check (...)` on every `insert` and `update` policy to prevent tenant-hopping or privilege escalation.
- Place `security definer` helper functions inside the `private` schema and set `set search_path = ''`.

## 4. PostgREST query safety

- Always destructure and check `error` on Supabase calls (`const { data, error } = await ...`). `anti-slop/require-supabase-error-check` blocks ignored errors.
- Chain `.select()` after `.insert()`, `.update()`, or `.delete()` when verifying affected rows. Silent 0-row RLS rejections return `error: null`.
- Use `.maybeSingle()` when zero rows is valid. Reserve `.single()` for cases where zero rows is an error.
- Paginate list queries explicitly (PostgREST defaults to `max_rows = 1000`).

## 5. Storage, rate limiting, and Edge Functions

- Enforce RLS policies on `storage.objects` scoped by bucket and owner prefix. Never trust client-supplied MIME types alone.
- Serve user-uploaded files with `Content-Disposition: attachment` or block SVG uploads to prevent stored XSS.
- Rate-limit login, signup, password reset, OTP, and public write endpoints with a fail-closed distributed limiter (for example, Upstash Redis or a PostgreSQL token bucket).
- Verify webhook signatures with HMAC-SHA256 (`crypto.timingSafeEqual`) before using `createAdminClient()`.

## 6. Database CI and testing

Run local checks against `supabase start`:

```sh
pnpm db:lint
pnpm db:advisors
pnpm db:test
pnpm db:types
```

- Keep pgTAP tests under `supabase/tests/database/*.test.sql` proving cross-tenant `select`, `insert`, `update`, and `delete` denial.
- Keep unit and component tests using MSW (`onUnhandledRequest: 'error'`) instead of `vi.mock`.
- Require the `supabase` workflow check on `main`:

```sh
./scripts/configure-main-protection.sh OWNER/REPOSITORY --check supabase
```
