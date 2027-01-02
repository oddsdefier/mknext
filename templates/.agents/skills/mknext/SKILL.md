---
name: mknext
description: Set up and develop mknext Next.js apps. Use when installing mknext, creating or migrating a Next.js app, running sync, ci, audit, or doctor, writing TypeScript, React, or Vitest code under Oxlint, Landmines, and anti-slop, or fixing write-hook and supply-chain failures.
---

# mknext agent guide

Oxlint and pnpm enforce the rules here. This guide keeps you from tripping over them on the first edit.

Read `package.json` for script names, `oxlint.config.ts` for active rules, and `CONTEXT.md` for product terms.

## 1. Set up a project

Run these four commands in order:

```bash
# 1. Check prerequisites (Node ^22.22.2 or >=24.15.0; mknext rejects Node 23)
node -v && pnpm -v && gitleaks version && git --version

# 2. Check mknext on PATH (from a local clone, run: bash install.sh)
command -v mknext && mknext --version

# 3. Create the app outside the mknext repo (no prompts, no ANSI colors)
mknext <app-name> --yes --no-color

# 4. Verify the new app
cd <app-name> && mknext doctor --no-color && mknext audit --no-color && mknext ci --no-color
```

### Commands

| Goal                             | Command                                                          | Notes                                                                                                                     |
| -------------------------------- | ---------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| Create a new app                 | `mknext <name> --yes --no-color`                                 | Pass `--backend <supabase\|firebase\|convex\|neon-drizzle>`, `--agent <claude\|codex\|agy>`, `--preset <CODE>`, or `--region <REGION>`. Never run `create-next-app`. |
| Add backend setup skill          | `mknext add <backend> --dry-run`, then `mknext add <backend>`    | Installs `.agents/skills/setup-<backend>/{SKILL.md,REFERENCE.md}` for `supabase`, `firebase`, `convex`, or `neon-drizzle` and can launch an agent. |
| Preview setup                    | `mknext <name> --dry-run --yes --no-color`                       | Prints all 20 steps without writing files.                                                                                |
| Update an existing `.mknext` app | `mknext sync --dry-run`, then `mknext sync --no-color`           | Updates managed files and required packages. Saves backups in `.mknext-sync-backups/`.                                                 |
| Replace ESLint and Prettier      | `mknext migrate --dry-run`, then `mknext migrate --no-color`     | Works on npm or pnpm without `.mknext`. Saves backups in `.mknext-migrate-backups/`.                                      |
| Check setup or update deps       | `mknext doctor --no-color` (add `--update` to bump)              | Bumps direct deps with `--save-exact` under the release-age rule.                                                         |
| Check security and hooks         | `mknext audit --no-color` (add `--setup-safe-install` to repair) | Scans secrets, CVEs, `.env*`, workspace policy, and agent hooks.                                                          |
| Run full checks                  | `mknext ci --no-color` (add `--ci github` for `pnpm run build`)  | Runs 9 local checks in parallel.                                                                                          |

Claude Code (`.claude/settings.json`) and Antigravity (`.agents/hooks.json`) run write hooks right away. Codex (`.codex/hooks.json`) waits until you approve hooks once in an interactive session. Pi (`.pi/extensions/mknext-lint.js`) loads after you trust the project. Run `/reload` in Pi after editing a skill.

## 2. File ownership

| Owner                        | Paths                                                                                                                                                                                                                                                                                                                                                                                  | What to do                                                                |
| ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| `mknext` (`sync` overwrites) | `oxlint*.config.ts`, `.oxfmtrc.json`, `doctor.config.ts`, `tools/oxlint/anti-slop/`, `scripts/git-hooks/`, `scripts/lint-hook.mjs`, `scripts/configure-main-protection.sh`, `.husky/`, `.github/`, `.gitleaks.toml`, `.pi/extensions/mknext-lint.js`, `.agents/skills/mknext/SKILL.md`, `.agents/skills/setup-<backend>/`, `docs/SECURITY.md`, `docs/mknext.md`, `vercel.json` | Run `mknext sync` to update these. Do not edit them by hand.              |
| Project (`sync` keeps)       | `app/`, `components/`, custom `lib/utils.ts`, `next.config.ts`, `tsconfig.json`, `vitest.config.ts`, `vitest.setup.ts`, `vitest.server-only.ts`, custom `knip.json` entries, `proxy.ts`, `lib/supabase/*`, `lib/env.*`, `supabase/migrations/*`, `.gitignore`, `pnpm-workspace.yaml`, `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md`, `.agents/skills/<other>/`, custom `package.json` scripts | Edit these for app work. `sync` merges managed defaults into `knip.json`. |

## 3. Write hooks and blind spots

Claude (`.claude/settings.json`) and Codex (`.codex/hooks.json`) run Ultracite's built-in `pnpm exec ultracite fix --hook` on edits. Antigravity (`.agents/hooks.json`) and Pi (`.pi/extensions/mknext-lint.js`) call `scripts/lint-hook.mjs` (`oxlint --fix --quiet`, then `oxfmt --write`) because Ultracite does not support those two hook protocols. That catches mistakes early, not everything.

| What the hook misses                                               | Run this instead                                                                              |
| ------------------------------------------------------------------ | --------------------------------------------------------------------------------------------- |
| `--quiet` hides warnings (`warn`)                                  | `pnpm lint` and `pnpm run lint:complexity` (warns above 15, errors above 20)                  |
| Shell edits (`sed`, redirects, generators) skip write hooks        | `pnpm fix && pnpm check`                                                                      |
| Typecheck, tests, Knip, React Doctor, and audit skip per-edit runs | `pnpm run typecheck`, `pnpm run test:run`, `pnpm run knip`, `pnpm run doctor`, `mknext audit` |
| Codex hooks wait for approval, or Pi lacks project trust           | Approve once interactively, or run `pnpm check`                                               |

### Audit-only rules

Base Oxlint sets `reportUnusedDisableDirectives: 'error'`. If you put an inline `oxlint-disable` comment on a rule that lives only in `oxlint.audit.config.ts`, `oxlint --fix` deletes it or fails. Put audit-only exceptions in `oxlint.audit.config.ts` under `overrides` instead.

Run `pnpm run lint:audit:app` or `pnpm run lint:audit` for the wider ruleset. Never run `oxlint -W all` or `oxlint -W nursery`. Both turn back on rules kept off for React 19, Next.js App Router, and Oxfmt.

## 4. Code rules

Write code this way so the write hook passes on the first edit:

| Write                                                                                             | Never                                                                                                                            | Rule                                                                                                                                                     |
| ------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Decode input at the I/O boundary, then pass named domain types                                    | `unknown` params (except `cause`, inline `.catch` or `.then` rejection)                                                          | `anti-slop/no-unknown-parameters`                                                                                                                        |
| Discriminated unions, `'k' in x`, or `x is T` guard                                               | Bare `typeof` (except `=== 'undefined'`), `instanceof`                                                                           | `anti-slop/no-runtime-typeof`, `@nkzw/no-instanceof`                                                                                                     |
| Inferred return types, pinned with `satisfies` or a typed variable                                | Explicit return types on implementations (except `x is T`, `never`)                                                              | `landmines/no-explicit-return-types`                                                                                                                     |
| Top-level `import type { X } from '...'`                                                          | Inline `import { type X }`                                                                                                       | `import/consistent-type-specifier-style`                                                                                                                 |
| `interface User { ... }` for object types                                                         | `type User = { ... }`                                                                                                            | `typescript/consistent-type-definitions`                                                                                                                 |
| `T[]` for simple types, `Array<A \| B>` for unions or complex types                               | `Array<string>` or `(A \| B)[]`                                                                                                  | `typescript/array-type` (`array-simple`)                                                                                                                 |
| `for..of` or `flatMap`                                                                            | `.reduce()`, `.forEach()`                                                                                                        | `unicorn/no-array-reduce`, `no-array-for-each`                                                                                                           |
| Exhaustive union `switch` with no `default:`; primitive `switch` with `default:`                  | Redundant union `default:` or missing primitive `default:`                                                                       | `typescript/switch-exhaustiveness-check`                                                                                                                 |
| `count !== 0` or `item !== undefined`                                                             | Truthy checks on nullable numbers or objects                                                                                     | `typescript/strict-boolean-expressions`                                                                                                                  |
| `Intl.DateTimeFormat` with a `timeZone`                                                           | `new Date().toISOString().slice(0, 10)` or `.split('T')[0]`                                                                      | `anti-slop/no-utc-today-slice` (UTC drifts at midnight)                                                                                                  |
| `'utf-8'` with a hyphen                                                                           | `'utf8'`                                                                                                                         | `unicorn/text-encoding-identifier-case`                                                                                                                  |
| `cn` from `cnfast` (`lib/utils.ts`) and `cva`                                                     | `clsx`, `tailwind-merge`, `next/router`, `next/head`, `next/document`                                                            | `no-restricted-imports`, Oxfmt Tailwind sort                                                                                                             |
| Keep server code in Server Components, Actions, or Route Handlers                                 | Importing `server-only`, `next/headers`, `node:*`, `firebase-admin`, `@neondatabase/serverless`, `drizzle-orm`, `convex/nextjs`, or `{supabase,firebase}/{server,admin}` in `'use client'` | `anti-slop/no-server-import-in-client`                                                                                                                   |
| Verify server sessions with `auth.getClaims()` or `auth.getUser()`, and destructure `error`       | `auth.getSession()` in server code, ignoring Supabase `error`, or `SUPABASE_SECRET_KEY`/`sb_secret_`/`auth.admin` in client code | `anti-slop/no-supabase-server-get-session`, `require-supabase-error-check`, `no-service-role-in-client`                                                  |
| Put `@container` on a parent and `@md:` variants on a child                                       | `@container` and `@md:` on the same element                                                                                      | `landmines/no-self-container-query`                                                                                                                      |
| Handle or log rejected promises                                                                   | `void p.catch(() => {})` or empty rejection callbacks                                                                            | `landmines/no-silent-catch`                                                                                                                              |
| Directives, single-line `// WARNING:` or `// SAFETY:`, exported API TSDoc                         | Narrative comments, `TODO`, `FIXME`, `XXX`, `@todo`, `@nocommit`                                                                 | `landmines/no-comments`, `no-warning-comments`                                                                                                           |
| Domain names like `InvoiceRecord`                                                                 | Local names containing `shape` (`.shape` and `shapeRendering` are fine)                                                          | `anti-slop/no-shape-in-symbol-names`                                                                                                                     |
| Straight quotes, periods, and commas in app strings and JSX                                       | Curly quotes, em dashes, decorative emojis, AI filler words                                                                      | `anti-slop/no-ai-prose-tells` (off in tests)                                                                                                             |
| Real code behind small interfaces, plus MSW (`onUnhandledRequest` or `onUnhandledFrame: 'error'`) | `vi.mock`, `vi.doMock`, `vi.fn(impl)`, stubbed globals, patched prototypes, mutating imported objects                            | `landmines/no-test-doubles`, `no-imported-mutation`, `strict-msw`, `anti-slop/no-module-mocking`                                                         |
| Unconditional `expect()`, table-driven expected columns, and `beforeAll` setup                    | Conditional `expect()`, branching on `it.each` params, `Date.now()` bounds, or cold spawns and dynamic `import()` inside `it()`  | `landmines/no-conditional-expect`, `no-parameter-branch`, `no-elapsed-time-bound`, `no-cold-start-in-test`, `no-cold-import-in-test`, `no-shared-signal` |
| `await` the real call, or use `Promise.withResolvers()`                                           | Fixed `setTimeout` sleeps, `expect.poll` or `vi.waitFor` on spies, retries, bumped timeouts                                      | `landmines/no-fixed-sleep`, `no-unsignaled-poll`, `no-flake-masking`                                                                                     |

### Code examples

```ts
import type { User } from './types';

function isString(value: string | number): value is string {
  return typeof value === 'string';
}

export function buildUser(name: string) {
  return { name } satisfies User;
}

// SAFETY: caller validated non-empty JSON object at the I/O boundary
// oxlint-disable-next-line typescript/no-unsafe-type-assertion -- narrow validated payload
const user = raw as User;

const { promise: ready, resolve: markReady } = Promise.withResolvers<void>();
```

## 5. Common failures

| Failure                                               | Fix                                                                                                                                                                                     |
| ----------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `minimumReleaseAge` blocks an install                 | Wait 72 hours. For a security patch, add a dated exact `pkg@X.Y.Z` entry (and platform binaries) to `minimumReleaseAgeExclude` in `pnpm-workspace.yaml`. Never lower `4320`.            |
| `trustPolicy: no-downgrade` fails                     | Pin the last trusted exact version. Never remove `trustPolicy`.                                                                                                                         |
| Inline `oxlint-disable` disappears or errors          | Move the `lint:audit`-only exception to `oxlint.audit.config.ts` under `overrides`.                                                                                                     |
| `mknext` rejects Node                                 | Switch to Node `^22.22.2` or `>=24.15.0`. `mknext` rejects Node 23.                                                                                                                     |
| `cannot create an app inside the mknext directory`    | `cd` outside the `mknext` repo, or pass an outside target path.                                                                                                                         |
| `sync` or `migrate` fails mid-run                     | `mknext` restores managed files from `.mknext-*-backups/`. Reinstall `node_modules` if `pnpm` stopped mid-install.                                                                      |
| `pre-push` rejects a commit                           | Reword the commit to drop AI vendor names and attribution trailers. Never pass `--no-verify`.                                                                                           |
| `mknext audit` reports a secret leak                  | Remove `DATABASE_URL`, `*_SECRET`, `*_TOKEN`, `*_API_KEY`, `*_PASSWORD`, and `*_PRIVATE_KEY` from `'use client'` files and `NEXT_PUBLIC_*` vars. Untrack `.env*` except `.env.example`. |
| `landmines/no-flake-masking` flags `vitest.config.ts` | Remove global `testTimeout` and `hookTimeout` overrides. Use a per-file `allow` count only as a temporary ratchet while migrating slow suites.                                          |

## 6. Before you finish

- Install packages with `pnpm add --save-exact` (`-E`). Never add ESLint, Prettier, `clsx`, or `tailwind-merge`.
- Keep `minimumReleaseAge: 4320`, `minimumReleaseAgeStrict: true`, `trustPolicy: no-downgrade`, and `trustPolicyIgnoreAfter: 43200`.
- Write Conventional Commits and fill every heading in `.github/pull_request_template.md`.
- Leave AI vendor names and attribution trailers out of commits and PR bodies. Never pass `--no-verify` or `-n`.

If a rule blocks you, fix the code or move an audit-only override. Do not turn a rule off just to get green.

Report done only after:

1. `pnpm lint`, `pnpm run lint:complexity`, and `pnpm run format` pass with zero errors.
2. `mknext ci --no-color` and `mknext audit --no-color` pass (use `mknext ci --ci github --no-color` before opening a PR).
3. You kept every lint rule and `pnpm-workspace.yaml` policy intact, and named any skipped or failing check.
