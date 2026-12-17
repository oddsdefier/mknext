# mknext architecture

![mknext command and generated app flow](mknext-flow.svg)

[Pele](https://pele.run/) renders the [diagram source](mknext-flow.mmd).

## Template parts

`create` starts with shadcn's Next.js app.
It then copies these parts from `templates/`:

- `app/`, `lib/`, `next.config.ts`, and `tsconfig.json` set app defaults.
- Oxlint, Oxfmt, Vitest, React Doctor, and Knip configure checks.
- `.husky/`, `.claude/`, `.codex/`, and `.gitleaks.toml` add guards.
- `.github/` adds CI, pull request checks, and security jobs.
- `scripts/` adds Git hooks and the branch protection command.
- `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md`, and `docs/` guide work.
- `pnpm-workspace.yaml` and `.changeset/` set package and release rules.

`lib/update-package.mjs` writes pinned dependencies and package scripts.
`sync` refreshes mknext-owned templates in a generated app.
`--migrate` uses `lib/migrate-package.mjs` and copies missing lint and format configs from `templates/`.
It replaces ESLint and Prettier settings in an existing app.
It backs up changed files and keeps application source files.

## Folder layout

```text
mknext/
  package.json
  VERSION
  versions.env
  .changeset/
  install.sh
  bin/mknext
  lib/
    class-utilities.mjs
    claude-guard.sh
    codex-guard.sh
    config.sh
    log.sh
    merge-claude-settings.mjs
    merge-codex-hooks.mjs
    migrate-package.mjs
    oxlint.mjs
    resolve-safe-versions.mjs
    update-package.mjs
    commands/
      audit.sh
      ci.sh
      create.sh
      doctor.sh
      migrate.sh
      sync.sh
      uninstall.sh
      update.sh
  templates/
  tests/
  scripts/
    sync-version.mjs
  docs/
```

`bin/mknext` is the public entry point.
It reads config and starts one command.
It maps a first project-name argument to the existing `create --name` path.
Both create forms use the same parser and step functions.

`lib/commands` owns command behavior.
`templates` contains files copied into a generated app.
`versions.env` holds exact minimum-safe package versions and offline fallbacks.
`lib/resolve-safe-versions.mjs` resolves the newest compatible aged and trusted exact `X.Y.Z` version from the npm registry during `create`, `sync`, and `migrate`, unless `MKNEXT_PINNED=1`, `npm_config_offline=true`, or `--dry-run` is set.

The root `package.json` makes mknext a private Changesets package.
The root `.changeset` folder contains its Changesets config.
The version script copies the package version to `VERSION`.

## Install path

The installer copies program files to `~/.local/share/mknext`.
It writes a small command file to `~/.local/bin/mknext`.
That command starts the installed entry point.

The installer clones a release tag. Git compares content against the commit hash.
A local installer uses files from its own source folder.
The update command reads the newest release tag, then clones it.
The installed wrapper gives the active install prefix to the update command.

## Config path

The entry point loads config in this order:

1. Built-in defaults
2. User config
3. Project config
4. Command flags

Each later source replaces an earlier value.

## Create path

`create` resolves one target path.
It stops when that path exists.

The command runs one shared list of 20 steps.
A dry run prints the same list.
A dry run does not call the step actions.

Before step 4 (when not in `--dry-run`), `create` resolves all managed package versions (including `shadcn` once, so `init` and `eject` run the same exact version) against `templates/pnpm-workspace.yaml`.
The scaffold step passes the active, strict pnpm release-age and trust-policy (`no-downgrade`, `trustPolicyIgnoreAfter: 43200`) settings to both `shadcn init` and `shadcn eject`.
It then removes the generated ESLint and Prettier packages and files.
The base install runs again after mknext writes the pinned package manager and pnpm settings.
Tool installs pass `--save-exact`, and when `pnpm-lock.yaml` exists, `create` refreshes the lockfile with `pnpm install --lockfile-only --ignore-scripts` after stripping any `^`/`~` prefixes on scaffolded dependencies.

Later steps copy Oxlint, anti-slop, Oxfmt, Vitest, React Doctor, Knip, Gitleaks, and GitHub Actions files.
The default shadcn preset is `b67ek3WsVs`. It uses Base UI and Hugeicons.
The Changesets step copies its config without an interactive command.
The package update writes matching scripts and exact versions.
The final create step formats the completed app.

The create path does not write `.npmrc`.
It keeps the pnpm minimum release age active.
It enables strict checks (`minimumReleaseAgeStrict: true`) so installs fail when no mature version exists.
It writes exact dependency versions into `package.json`.

## CI path

`ci` uses files under the app's `node_modules/.bin` folder.
It does not use global lint, format, test, or type tools.

Safe checks run in parallel.
The command waits for every check.
One failed check makes the command fail.

Local CI also runs `pnpm audit` and Gitleaks from `PATH`.
This keeps npm advisories and committed secrets outside the app build.

The pre-commit hook uses the Gitleaks staged scan.
It can stop a staged secret before the commit exists.

The generated GitHub Actions workflow has two required jobs: `security` and `quality`.
The security job audits dependencies and scans Git history.
The quality job runs lint, format, React, Knip, test, type, and build checks.
The generated setup script can require both jobs on `main` after the GitHub repository exists.

## Doctor path

`doctor` checks the command and current app setup.
It checks that Gitleaks is on `PATH`.
When setup is healthy, `--update` updates direct dependencies through pnpm.
The update enforces the minimum release age and does not change its config.

## Audit path

`audit` runs these project security checks:

- Gitleaks scans commit history and local directory for plaintext secrets.
- `pnpm audit` verifies dependency graphs against published CVE advisories.
- The Git check detects tracked `.env*` files.
- The audit checks `'use client'` files for server variables such as `DATABASE_URL` and secret keys.
- The audit checks workflows for explicit permissions.
- The audit checks the strict three-day release delay (`minimumReleaseAge: 4320` and `minimumReleaseAgeStrict: true`).
- `--setup-safe-install` backs up shell configuration. It creates `.bashrc.mknext.bak` or `.zshrc.mknext.bak`. It adds Socket.dev wrappers (`@socketsecurity/cli`) to check package installs for malware.

Missing pnpm or Gitleaks makes the audit fail.
The audit checks every generated supply-chain setting.

## Sync path

`sync` updates mknext-owned configuration files.
It preserves application-owned files and custom package scripts.
Application-owned files include Next.js and TypeScript configuration.
They also include `.gitignore` and `pnpm-workspace.yaml`.
Sync preserves custom helpers in `lib/utils.ts` and `src/lib/utils.ts`.
It converts standard class helpers to `cnfast`.
It resolves newest safe exact versions within each package's compatible range (never downgrading an exact in-range version already in `package.json`, and keeping `knip.json` `$schema` in sync with `knip`), skips resolution on `--dry-run`, installs those packages, and preserves unrelated dependency ranges.
It backs up managed files before package installation.
It restores those files after a failed update.

## Tool boundaries

Oxlint owns general lint rules.
The anti-slop rules are an Oxlint plugin.

Oxfmt owns formatting.
It sorts Tailwind CSS classes with the generated app stylesheet.
No Prettier config is generated.

React Doctor owns React checks.
React Grab provides development element selection.
The `cnfast` package merges conditional Tailwind CSS classes.
`lib/class-utilities.mjs` plans standard helper updates and dependency changes.
Migration and sync share that plan.
They preserve custom helpers and packages with other source references.
Knip owns unused code and dependency checks.
Vitest owns tests.
TypeScript owns type checks.

Generated apps do not install or configure ESLint.
