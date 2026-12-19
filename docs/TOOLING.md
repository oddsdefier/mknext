# Tooling guide

This guide explains every tool that `mknext` installs in a Next.js app.
It shows what each tool checks, where its config lives, and which command runs it.

## Quick map

| Tool | Job | Config file | Command |
| --- | --- | --- | --- |
| Oxlint and `oxlint-tsgolint` | Lint code with TypeScript types | `oxlint.config.ts` | `pnpm lint` |
| Ultracite | Shared lint presets, check, fix, and agent hooks | `oxlint.config.ts` | `pnpm check`, `pnpm fix`, `pnpm lint:doctor` |
| `@cloudflare/oxlint-config` | Strict code quality rules | `oxlint.config.ts` | `pnpm lint` |
| `@interfere/landmines` | Anti-fragility code and test rules | `oxlint.config.ts` | `pnpm lint`, `pnpm lint:audit` |
| Local `anti-slop` plugin | Boundary, secret, Supabase, and prose rules | `tools/oxlint/anti-slop/` | `pnpm lint` |
| Oxfmt | Format code and sort Tailwind classes | `.oxfmtrc.json` | `pnpm format`, `pnpm format:write` |
| Vitest and Testing Library | Run server and browser unit tests | `vitest.config.ts` | `pnpm test`, `pnpm test:run`, `pnpm test:coverage` |
| React Doctor | Catch Next.js and React security bugs | `doctor.config.ts` | `pnpm run doctor` |
| Knip | Find unused files, exports, and packages | `knip.json` | `pnpm knip` |
| `cnfast` | Merge conditional Tailwind class names | `lib/utils.ts` | Imported as `cn` |
| `server-only` | Stop client bundles from importing server files | Package import | `import 'server-only'` |
| React Grab | Inspect React components in the browser | Dev dependency | Active in development |
| Husky and lint-staged | Run checks on commit and push | `.husky/`, `package.json` | Automatic on Git actions |
| Gitleaks | Detect leaked keys and passwords | `.gitleaks.toml` | `pnpm secrets` |
| Changesets | Manage versions and changelogs | `.changeset/config.json` | `pnpm changeset` |
| pnpm workspace policy | Block fresh or untrusted npm releases | `pnpm-workspace.yaml` | Automatic on `pnpm` installs |

## Linting layers

`oxlint.config.ts` stacks four rule layers in one fast linter.
Generated apps never install ESLint.

### 1. Ultracite

Ultracite provides ready-made Oxlint presets for `core`, `react`, `next`, and `vitest`.
`oxlint.config.ts` extends Ultracite first so later layers keep full control of rule severities.

Ultracite also gives you three shortcut commands:

- `pnpm check` runs Oxfmt and Oxlint together in read-only mode.
- `pnpm fix` formats files and applies safe Oxlint auto-fixes.
- `pnpm lint:doctor` checks whether your linter and formatter match Ultracite's expectations.

Claude Code and Codex also call `pnpm exec ultracite fix --hook` after every file edit.

### 2. Cloudflare Oxlint config

`@cloudflare/oxlint-config` loads right after Ultracite.
It brings in `@nkzw/oxlint-config` under the `quality/*` prefix.
These rules ban `instanceof`, require strict type narrowing, and catch subtle JavaScript bugs.

### 3. Landmines

`@interfere/landmines` enforces 20 rules during normal linting and 1 extra rule during audits.
It stops common patterns that hide real failures:

- It blocks explicit return types on normal functions so TypeScript infers exact shapes.
- It blocks silent `.catch(() => {})` handlers that swallow errors.
- It blocks module mocks, conditional `expect` calls, fixed sleeps, and timeout hikes in tests.
- It blocks narrative comments while allowing `// WARNING:`, `// SAFETY:`, and exported API docs.

### 4. Local anti-slop rules

Eleven custom rules live in `tools/oxlint/anti-slop/rules/`.
They guard problems specific to modern Next.js apps and AI-written code:

- `no-server-import-in-client` blocks server modules inside `'use client'` files.
- `no-service-role-in-client` blocks database URLs and service-role keys in client code.
- `no-supabase-server-get-session` blocks unsafe `auth.getSession()` calls on the server.
- `require-supabase-error-check` requires destructuring and handling `error` on Supabase queries.
- `no-unknown-parameters` requires typed domain inputs after boundary validation.
- `no-runtime-typeof` prefers tagged unions and type guards over bare `typeof` checks.
- `require-safety-comment-for-type-assertion` requires a `// SAFETY:` note above unsafe casts.
- `no-utc-today-slice` blocks `.toISOString().slice(0, 10)` because UTC shifts dates at midnight.
- `no-module-mocking` catches `{ spy: true }` Vitest mocks missed by Landmines.
- `no-shape-in-symbol-names` rejects vague local identifiers containing `shape`.
- `no-ai-prose-tells` flags curly quotes, em dashes, decorative emojis, and AI buzzwords in UI copy.

### Audit and complexity configs

Two extra Oxlint configs exist for deeper sweeps:

- `pnpm lint:audit` runs `oxlint.audit.config.ts` across the full repo with wider security and style rules.
- `pnpm lint:audit:app` runs the same audit on app code only, skipping tests and configs.
- `pnpm lint:complexity` runs `oxlint.complexity.config.ts`. It warns above complexity 15 and fails above 20.

## Formatting with Oxfmt

Oxfmt replaces Prettier and reads `.oxfmtrc.json`.
It formats JavaScript, TypeScript, JSON, CSS, and Markdown across multiple CPU threads.
It also sorts imports and sorts Tailwind CSS classes using `app/globals.css`.

Run `pnpm format` to verify formatting in CI.
Run `pnpm format:write` to rewrite files in place.

## Testing and code health

### Vitest and Testing Library

`vitest.config.ts` splits tests into two projects so each test uses the right runtime:

- The `server` project runs `*.test.ts`, `*.integration.ts`, and `*.server.test.*` in Node. It stubs `server-only` through `vitest.server-only.ts`.
- The `client` project runs `*.test.tsx` in `jsdom` with `@testing-library/jest-dom` loaded by `vitest.setup.ts`.

V8 coverage runs through `pnpm test:coverage` and writes text and `lcov` reports.

### React Doctor

`doctor.config.ts` turns on 11 blocking Next.js and React security rules.
It catches tokens in web storage, weak cookies, raw SQL risks, and client secrets.
It also flags missing `Suspense` around `useSearchParams`.
Run `pnpm run doctor` to check the app.

### Knip

`knip.json` finds dead files, dead exports, and unused packages in `package.json`.
`mknext` keeps the `$schema` URL matched to your installed `knip` version.
Run `pnpm knip` after refactoring or deleting features.

### cnfast and server-only

`lib/utils.ts` exports `cn` from `cnfast`.
`mknext` removes `cn`, `clsx`, and `tailwind-merge` so only one class helper exists.
`server-only` stays installed as a runtime guard for server modules, database clients, and private env loaders.

## Security, Git hooks, and agent guards

### Git hooks

Husky stores hooks in `.husky/` and `mknext` activates `core.hooksPath` during app creation.

- `pre-commit` runs Gitleaks on staged changes, runs `lint-staged` with Oxlint and Oxfmt, runs `pnpm typecheck`, and runs `pnpm test:run`.
- `commit-msg` calls `scripts/git-hooks/commit-msg.sh` to strip AI attribution trailers.
- `pre-push` calls `scripts/git-hooks/pre-push.sh` to block commits that still contain AI vendor marks.

### Coding agent write hooks

`mknext` wires fast lint-and-format hooks for four coding agents:

- Claude Code uses `.claude/settings.json` to run `pnpm exec ultracite fix --hook` on `Write` and `Edit`.
- Codex uses `.codex/hooks.json` to run `pnpm exec ultracite fix --hook` on `apply_patch`.
- Antigravity uses `.agents/hooks.json` to call `scripts/lint-hook.mjs`, which runs `oxlint --fix --quiet` and `oxfmt --write`.
- Pi uses `.pi/extensions/mknext-lint.js` to call `scripts/lint-hook.mjs` after file writes and edits.

Write hooks hide warnings and skip type checks, tests, and Knip.
Run `mknext ci` before finishing a task.

### Production env guards

Claude hooks in `.claude/settings.local.json` and `.claude/hooks/` block reads of `.env.production` and similar production files.
They also block pull request bodies carrying AI attribution marks.
Codex gets matching shell command hooks in `.codex/hooks/` when a `.codex` folder is present.

## Supply-chain protection

`mknext` protects package installs at two layers:

- `pnpm-workspace.yaml` sets `minimumReleaseAge: 4320`, `minimumReleaseAgeStrict: true`, `trustPolicy: no-downgrade`, and `trustPolicyIgnoreAfter: 43200`. Every release must age 3 days and keep its publisher trust before `pnpm` installs it.
- `pnpm add --save-exact` writes exact `X.Y.Z` versions without `^` or `~` ranges.

You can also run `mknext audit --setup-safe-install`.
That command adds Socket.dev `@socketsecurity/cli` shell wrappers so `npm` and `pnpm` check packages before installing them.

## Optional agent-guided backends

Backend SDKs change fast, so `mknext` avoids hardcoding backend boilerplate.
Instead, `mknext create --backend <name>` or `mknext add <name>` copies official-source setup skills to `.agents/skills/setup-<name>/`.

Supported free-tier backends are:

- `supabase` for Postgres, Auth, Storage, Row Level Security, and local Docker CLI.
- `firebase` for Firebase Auth, Cloud Firestore, Storage, Security Rules, and Local Emulator Suite.
- `convex` for Convex reactive database, server functions, and App Router server rendering.
- `neon-drizzle` for Neon serverless Postgres, Drizzle ORM, and Drizzle Kit SQL migrations.

Each skill includes `SKILL.md` for workflow steps and `REFERENCE.md` with official doc links and security rules.
Pass `--agent claude`, `--agent codex`, or `--agent agy` to launch your coding agent with that skill.
`mknext audit` and `anti-slop` enforce client-isolation rules for all four backends.
