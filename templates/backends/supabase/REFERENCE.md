# Supabase reference for Next.js

## Official primary sources

Verify current signatures against these official pages before writing code:

- [Next.js quickstart](https://supabase.com/docs/guides/getting-started/quickstarts/nextjs)
- [Creating SSR clients for Next.js](https://supabase.com/docs/guides/auth/server-side/creating-a-client?queryGroups=framework&framework=nextjs)
- [API keys using `sb_publishable_` and `sb_secret_`](https://supabase.com/docs/guides/getting-started/api-keys)
- [Server JWT verification with `getClaims`](https://supabase.com/docs/reference/javascript/auth-getclaims)
- [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security)
- [Local development and CLI](https://supabase.com/docs/guides/local-development)
- [CLI testing and linting](https://supabase.com/docs/guides/local-development/cli/testing-and-linting)
- [Next.js 16 `proxy.ts` convention](https://nextjs.org/docs/app/api-reference/file-conventions/proxy)

## Free tier notes

- The Supabase Free plan includes Postgres, Auth, Storage, Realtime, and Edge Functions with local Docker development through the Supabase CLI.
- Inactive free projects pause after 7 days. Local development runs offline with `pnpm exec supabase start`.

## Environment contract

```env
# Safe for browser and SSR cookie client, bounded by RLS
NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:54321
NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=sb_publishable_replace_me

# Server-only secret key that bypasses RLS. Never prefix with NEXT_PUBLIC_.
SUPABASE_SECRET_KEY=sb_secret_replace_me
```

- Omit `SUPABASE_PROJECT_ID` from `.env.local` when running `supabase start` locally.
- Keep `supabase/.temp/`, `supabase/.branches/`, and `supabase/signing_keys.json` untracked. Both `.gitignore` and `mknext audit` enforce this rule.

## Security and architecture rules

### Authentication and `proxy.ts`

- Refresh session cookies in `proxy.ts` with `createServerClient` from `@supabase/ssr`.
- Verify sessions on the server with `supabase.auth.getClaims()` for local JWKS verification, or with `supabase.auth.getUser()` to check revoked sessions.
- Never call `supabase.auth.getSession()` in `proxy.ts`, Server Components, Server Actions, or Route Handlers. The `anti-slop/no-supabase-server-get-session` rule blocks it.
- Enforce authorization inside every Server Action, Route Handler, and data access function. Never rely on `proxy.ts` alone.
- Keep `lib/supabase/admin.ts` outside `app/` routes and Server Actions. Use it only in webhook or background-job modules after verifying HMAC signatures with `crypto.timingSafeEqual`.

### PostgreSQL Row Level Security

- Add an initial prelude migration that revokes default `public` schema grants from `anon` and `authenticated` for new tables, functions, and sequences.
- Enable Row Level Security with `alter table ... enable row level security` in the same migration that creates each exposed table.
- Scope every policy to `authenticated` or `anon`, wrap authentication calls in scalar subqueries such as `(select auth.uid())`, add btree indexes on policy columns such as `user_id` and `org_id`, and include `with check (...)` on `insert` and `update`.
- Place `security definer` helper functions in a `private` schema with `set search_path = ''`.

### PostgREST query rules

- Destructure and handle `error` on every query, as in `const { data, error } = await ...`. The `anti-slop/require-supabase-error-check` rule enforces this check.
- Chain `.select()` after `.insert()`, `.update()`, or `.delete()` when verifying affected rows.
- Call `.maybeSingle()` when zero rows is valid, and call `.single()` only for required rows.
- Paginate list queries with `range(...)` or cursor pagination.

### Storage and testing

- Enforce Row Level Security on `storage.objects` scoped by bucket and owner prefix. Serve untrusted uploads with `Content-Disposition: attachment` or reject SVG uploads.
- Keep pgTAP tests under `supabase/tests/database/*.test.sql` to prove cross-tenant denial.
- Use MSW with `onUnhandledRequest: 'error'` instead of `vi.mock` for unit and component tests.

## Recommended `package.json` scripts

```json
{
  "db:types": "supabase gen types typescript --local > types/supabase.ts",
  "db:lint": "supabase db lint --schema public --fail-on warning",
  "db:advisors": "supabase db advisors --type security --fail-on error",
  "db:test": "supabase test db"
}
```
