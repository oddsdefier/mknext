# mknext

## 1.7.0

### Minor Changes

- Harden Next.js, React, TypeScript, Oxlint, Vitest, and security defaults, improve safe version resolution and sync preservation, and add the opt-in Supabase addon (`mknext add supabase` and `mknext create --supabase`).

## 1.6.0

### Minor Changes

- ef65c51: Upgrade `@interfere/landmines` to `0.4.0` with 20 base rules and `landmines/no-inline-hex-encoding` in audit, resolve conflicting Oxlint and anti-slop rules, add unified write-level lint hooks (`scripts/lint-hook.mjs` plus Pi extension and non-TTY `mknext audit` output), and ship the portable `docs/mknext.md` guide and `.agents/skills/mknext/SKILL.md` skill on `create` and `sync`.

## 1.5.0

### Minor Changes

- a3dfce9: Switch generated class helpers from `cn` to `cnfast`.
  Convert standard `cn`, `clsx`, and `tailwind-merge` helpers in `lib/utils` and `src/lib/utils` during `sync` and `migrate`.
  Preserve custom helpers and packages still referenced in source files.
  Enable `minimumReleaseAgeStrict: true` in new apps, apply the 72-hour strict release-age check to `shadcn eject` during `mknext create`, and require `minimumReleaseAgeStrict: true` in `mknext audit`.
  Update `mknext sync` to require pnpm, preserve `package.json` `type`, custom scripts, unrelated dependency ranges, and `lint-staged` commands, install pinned packages, format only managed configs, and restore managed files on failure, including removing newly created `tools/oxlint/anti-slop`.
  Use POSIX `grep -Fxq` without requiring `rg` during `mknext sync`.
  Create missing managed files during `mknext migrate` instead of exiting early.
  Run `build` after `typecheck` in `mknext ci --ci github`.
  Verify that `block-ai-pr-attribution.sh` is executable during guard hook verification.
  Switch `strip-ai-pr-body.yml` from `pull_request_target` to `pull_request` with a same-repository guard.
- aa1e59b: Add `lib/resolve-safe-versions.mjs` to resolve the newest exact `X.Y.Z` version within each managed package's compatible range (`^`, `~`, or lockstep pairs for React, Tailwind CSS, and Oxlint) that passes `minimumReleaseAge` (honoring `minimumReleaseAgeExclude`) and `trustPolicy: no-downgrade` (`_npmUser.trustedPublisher` > `dist.attestations` > none within `trustPolicyIgnoreAfter`), while keeping `versions.env` as exact minimum-safe floors and offline fallbacks.
  Wire safe version resolution into `mknext create` (resolving `shadcn` once for `init` and `eject`), `mknext sync` (preserving exact in-range versions already in `package.json`), and `mknext migrate`, updating generated `knip.json` `$schema` to the resolved `knip` version and skipping network lookups on `--dry-run`, `MKNEXT_PINNED=1`, or `npm_config_offline=true`.
  Pass `PNPM_CONFIG_TRUST_POLICY=no-downgrade` and `PNPM_CONFIG_TRUST_POLICY_IGNORE_AFTER=43200` alongside the release-age settings on both `shadcn init` and `shadcn eject` in `mknext create`.
  Pass `--save-exact` to `pnpm add` in `mknext create` and refresh `pnpm-lock.yaml` with `pnpm install --lockfile-only --ignore-scripts` after stripping `^`/`~` prefixes so `pnpm install --frozen-lockfile` succeeds immediately on a fresh app.
- a3dfce9: Upgrade generated linting to `oxlint --type-aware` with `oxlint-tsgolint`, `@cloudflare/oxlint-config`, and ten `@interfere/landmines` error rules.
  Add `oxlint.audit.config.ts` with filtered `lint:audit` and `lint:audit:app` scripts.
  Replace 10 local `anti-slop` rules with `no-ai-prose-tells` and `no-utc-today-slice`, keeping 7 local rules total with `no-module-mocking` narrowed to Vitest `{ spy: true }` calls.
  Exempt the first non-rest parameter of inline `.catch()` and `.then()` rejection handlers in `anti-slop/no-unknown-parameters`.
  Keep `complexity` as an error above 20 outside tests, warn above 300 lines per function, add a `scripts/**` override, and adjust warning severities.
  Restore full default elements for `jsx-a11y/alt-text`, add a directive `ignorePattern` to `capitalized-comments`, and configure Oxlint `settings` for `Image` and `Link`.
  Disable `typescript/prefer-namespace-keyword`, enable `typescript/no-implied-eval` and `typescript/prefer-promise-reject-errors` as errors on TypeScript files, and move `react/react-in-jsx-scope` (`off`) from base to `oxlint.audit.config.ts`.
  In `oxlint.audit.config.ts`, scope 51 `vitest/*` rules to test files and disable `unicorn/new-for-builtins` on TypeScript files.
  In `oxlint.audit.config.ts`, disable 8 Pages Router `nextjs/*` rules, 12 unconfigured no-op rules, and 4 obsolete rules, and allow `preferredRegion` exports plus default exports in `./proxy.{js,ts}` and `src/proxy.{js,ts}`.
  Run only the `complexity` rule (warning above 15) in `oxlint.complexity.config.ts`, reusing `ignorePatterns` and complexity-disabled overrides from `oxlint.config.ts`.
  Update `mknext ci` to run `oxlint --type-aware`, `mknext sync` to upgrade default `oxlint .` scripts, and `mknext migrate` to install the new stack when no Oxlint config exists.
  Raise required Node.js from `>=22` to `^22.18.0 || >=24.0.0` in `mknext`, generated apps, and `mknext doctor`, and switch generated GitHub CI to Node 24 with `typecheck` before `lint`.
  Exclude `.mknext-sync-backups` and `.mknext-migrate-backups` from generated `tsconfig.json` and `.oxfmtrc.json`, and adjust generated shadcn `button.tsx` and `theme-provider.tsx` for the new rules.
  Align generated ignore patterns across `oxlint.config.ts` (`coverage/**`, `.vercel/**`) and `.oxfmtrc.json` (`out/**`, `build/**`, `coverage/**`, `.vercel/**`, `.react-doctor/**`, `next-env.d.ts`).
  Update generated `knip.json` `$schema` to `6.56.0`.
- 1192c1a: Pin `ultracite` `8.3.2` and bump `@interfere/landmines` to `0.1.1` in `versions.env`, root `package.json`, `lib/oxlint.mjs`, and `mknext create`.
  Raise the Node.js requirement to `^22.22.2 || >=24.15.0` (`NODE_MIN_VERSION=22.22.2`) and validate full semver in `mknext doctor`.
  Extend Ultracite `core`, `react`, `next`, and `vitest` presets before `@cloudflare/oxlint-config` in `templates/oxlint.config.ts`, preserving existing rule options, severities, curated exclusions, TS-only overrides, and non-weakened `oxlint.audit.config.ts` rules.
  Add `check` (`ultracite check`), `fix` (`ultracite fix`), and `lint:doctor` (`ultracite doctor`) scripts to generated apps while preserving custom user scripts during `mknext sync` and keeping `.oxfmtrc.json` unchanged.
  Merge Ultracite's `PostToolUse` write hook (`pnpm exec ultracite fix --hook`) idempotently for existing `.claude/` and `.codex/` configs and ignore `/.claude/settings.local.json`.

## 1.4.2

### Patch Changes

- Show the project chart in the README and document migration and template parts.

## 1.4.1

### Patch Changes

- Fix macOS shell parsing in the generated Claude hook.
  Test missing guard dependencies on Linux and macOS.

## 1.4.0

### Minor Changes

- Add project context, clearer checks, and a Pele project diagram.
  Expand generated-app and repository CI checks.

## 1.3.1

### Patch Changes

- 43cc73a: Fix migration installation flags for project-pinned pnpm 12.3.1.
  Use `--no-prod` instead of the unsupported `--prod=false` form.
  Check production and development dependencies under production NODE_ENV.
  Test older pnpm, current pinned pnpm, and npm in CI.
  Preserve project package-manager pins and release-age policy settings.

## 1.3.0

### Minor Changes

- Add `mknext --migrate` for existing npm and pnpm projects.
  Preserve source files and convert existing Prettier preferences.
  Support previews, configuration backups, rollback, and repeat runs.

### Patch Changes

- Eject shadcn styles to remove the vulnerable braces dependency chain.
  Check generated-app security, production builds, and React Doctor compatibility.
- Update Next.js, React, pnpm, Oxlint, and the pinned tool stack.
  Update shell-quote to fix its critical command-injection flaw.

## 1.2.0

### Minor Changes

- 0161953: Add Claude Code production environment guard hooks and settings synchronization to prevent Claude from reading protected `.env` files.
- 0161953: Add Codex CLI production environment guard hooks and non-destructive `.codex/hooks.json` synchronization.
- 4fad3f0: Enforce local pre-push hook and Claude PreToolUse hook to block AI attribution before push and PR creation.
- 4908c64: Add a `doctor --update` flag, keep the Claude environment guard on by default and skip it with a report when its tools are missing, add a repository CI workflow. Fix the audit workflow-permissions check, which rejected the valid inline `permissions: {contents: read}` form.
- 0161953: Add unified AGENTS.md template with strict ASD-STE100 terse output style and CLAUDE.md pointing to AGENTS.md
- 883a877: Add an `mknext uninstall` command that removes the CLI from its install prefix. Ask for confirmation before the short `mknext <name>` form creates an app. Reject a create target inside the mknext source or install directory.
- 8e4d846: Add commit message attribution stripper hook, Claude attribution suppression in settings, and pull request body AI attribution protection.

### Patch Changes

- 0161953: Ignore agent scratchpads, draft plans, specs, and temporary docs in generated `.gitignore`.
- 4908c64: Add shell linting, repository consistency checks, and the missing project files.
  
  - `tests/repo_consistency_test.sh` runs ShellCheck, compares the release pin in
    `install.sh` against `versions.env`, and compares the files shared between the
    repository root and `templates/`.
  - Repository CI now runs ShellCheck, `pnpm audit`, and Gitleaks.
  - Add `LICENSE`, `SECURITY.md`, `CONTEXT.md`, and a Dependabot config for actions.
  
  `create` now renames the branch to `main` and offers the first commit.
  
  `install.sh` and `mknext update` now clone the newest `vX.Y.Z` git tag.
  This removes `MKNEXT_RELEASE_REF` and `MKNEXT_SOURCE_SHA256`.
  Update moved to the newest release, not the commit it shipped with.
  Both commands now need `git` instead of `curl` and `sha256sum`.
  
  The release workflow now tags `main` when `VERSION` changes.

## 1.1.0

### Minor Changes

- 47d9b4c: Add Knip checks to generated apps and local and remote CI.
- 263153d: Add React Grab and replace the class utility packages with `cn`.
- bd95e13: Add the `mknext update` command for public installer updates.
- 47d9b4c: Use Base UI preset `b67ek3WsVs` with Hugeicons in generated apps.
- 0a72ebc: Add polished CLI UI with styled headers, step timers, guided prompts, health reports, the `mknext sync` command, extended CI targets (`local` and `github`), and the `mknext audit` command with automated security gates and shell safe install (`--setup-safe-install`) supply chain protection.
- 9dc2ada: Add secret scans, dependency audits, remote CI, and main branch protection setup to generated apps.
- 263153d: Enable built-in Tailwind CSS class sorting in Oxfmt.
- 47d9b4c: Update direct dependencies through pnpm when Doctor finds a healthy app.
- eaffb88: Create Next.js apps through the configurable shadcn preset template.

### Patch Changes

- 47d9b4c: Copy the standard Next.js `.gitignore` into generated apps.
- ec0bbba: Document the public one-line GitHub installer command.
- c3c4981: Fix self-update crash by using atomic swaps for installation directories.
