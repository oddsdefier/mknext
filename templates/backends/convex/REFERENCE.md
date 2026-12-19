# Convex reference for Next.js

## Official primary sources

Verify current signatures against these official pages before writing code:

- [Next.js quickstart](https://docs.convex.dev/quickstart/nextjs)
- [Next.js App Router server rendering with `preloadQuery` and `fetchQuery`](https://docs.convex.dev/client/nextjs/app-router/server-rendering)
- [Authentication overview](https://docs.convex.dev/auth/overview)
- [Convex Auth](https://docs.convex.dev/auth/convex-auth)
- [Schemas](https://docs.convex.dev/database/schemas)
- [Argument and return validation](https://docs.convex.dev/functions/validation)
- [Deploying with Vercel](https://docs.convex.dev/production/hosting/vercel)

## Free tier notes

- The Convex Free plan includes a reactive document database, real-time subscriptions, file storage, scheduled jobs, and TypeScript code generation in `convex/_generated`.
- Running `pnpm exec convex dev` provisions a free development deployment and writes `NEXT_PUBLIC_CONVEX_URL` to `.env.local`.

## Environment contract

```env
# Public Convex deployment URL, safe for the browser
NEXT_PUBLIC_CONVEX_URL=https://your-deployment.convex.cloud

# CI deployment key only. Never prefix with NEXT_PUBLIC_ or commit.
# CONVEX_DEPLOY_KEY=prod:your-deployment|replace_me
```

- Keep `.convex/` and `.env.local` untracked. Both `.gitignore` and `mknext audit` enforce this rule.
- Store third-party backend secrets in Convex environment variables with `pnpm exec convex env set ...`, never in client bundles.

## Security and architecture rules

### Function visibility and validation

- Declare `args` validators with `v.*` from `convex/values` on every `query`, `mutation`, and `action`.
- Use `internalQuery`, `internalMutation`, and `internalAction` for scheduled jobs, webhooks, and privileged operations that browsers must not call.
- Never trust client-supplied user IDs. Read the caller identity from `await ctx.auth.getUserIdentity()` inside every protected function and verify resource ownership before reading or writing documents.
- Define tables and indexes with `defineSchema(...)` in `convex/schema.ts` to avoid full-table scans on production queries.

### Next.js App Router integration

- Keep `ConvexClientProvider` in a `'use client'` file and mount it in `app/layout.tsx`.
- Use `fetchQuery` for non-reactive Server Component reads, or `preloadQuery` and `usePreloadedQuery` for server rendering with live WebSocket updates. Import `convex/nextjs` in server files only, because `anti-slop/no-server-import-in-client` blocks it in `'use client'` files.
- Pass `{ token }` to `fetchQuery` and `preloadQuery` when reading authenticated server data.

### TypeScript and linter compatibility

- `convex dev` generates `convex/_generated/**`, and `oxlint.config.ts` ignores that folder.
- Run `pnpm exec convex dev --once` or `pnpm exec convex codegen` before `pnpm typecheck` whenever `convex/` functions or schemas change.
