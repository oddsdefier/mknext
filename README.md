# mknext

`mknext` is a Bash command-line tool for macOS and Linux.
It creates a Next.js app with a complete, ready-to-run tool set.
It also audits, updates, and migrates existing apps.

![mknext commands and generated app templates](docs/mknext-flow.svg)

[Pele](https://pele.run/) renders the [diagram source](docs/mknext-flow.mmd).

## What each tool does

Generated apps skip ESLint and Prettier.
Every tool below has one clear job.
Read the [Tooling guide](docs/TOOLING.md) for config files, scripts, and rule details.

### App core

- **Next.js App Router, TypeScript, and React Compiler.** These provide the web framework, type checker, and automatic React render compiler.
- **Tailwind CSS and shadcn/ui.** Tailwind styles the app. `mknext` ejects shadcn styles into `app/globals.css` and removes the shadcn CLI package.
- **cnfast.** This lightweight helper merges conditional Tailwind class names in `lib/utils.ts`. It replaces `cn`, `clsx`, and `tailwind-merge`.
- **server-only.** Importing `server-only` stops client components from bundling server secrets or database code.

### Linting and formatting

- **Oxlint and `oxlint-tsgolint`.** Oxlint replaces ESLint and checks TypeScript types with `pnpm lint`. It runs much faster than ESLint.
- **Ultracite.** Ultracite supplies shared Oxlint presets for `core`, `react`, `next`, and `vitest`. It adds `pnpm check` to verify code, `pnpm fix` to auto-fix issues, and `pnpm lint:doctor` to inspect setup health. Claude and Codex also run Ultracite on file edits.
- **Cloudflare Oxlint config.** `@cloudflare/oxlint-config` adds strict `quality/*` rules on top of Ultracite.
- **Landmines.** `@interfere/landmines` adds 20 base rules and 1 audit rule. It blocks silent error catches, fragile tests, and explicit return types on normal functions.
- **Local anti-slop rules.** Eleven custom rules live in `tools/oxlint/anti-slop/`. They catch server imports in client files, leaked secrets, bad Supabase session calls, UTC date bugs, and AI filler text.
- **Extra lint views.** Run `pnpm lint:audit` or `pnpm lint:audit:app` for deeper checks, and run `pnpm lint:complexity` to catch oversized functions.
- **Oxfmt.** Oxfmt replaces Prettier through `.oxfmtrc.json`. It formats files, sorts imports, and sorts Tailwind CSS classes with `pnpm format` and `pnpm format:write`.

### Testing and code health

- **Vitest, Testing Library, and V8 coverage.** Vitest runs server tests in Node and component tests in `jsdom`. Run `pnpm test`, `pnpm test:run`, or `pnpm test:coverage`.
- **React Doctor.** React Doctor enforces 11 Next.js and React security rules as errors in `doctor.config.ts`. Run it with `pnpm run doctor`.
- **Knip.** Knip scans the project for unused files, unused exports, and unused packages. Run it with `pnpm knip`.
- **React Grab.** React Grab runs in development so you can inspect rendered React elements in the browser.

### Security, Git hooks, and agent guards

- **Husky and lint-staged.** Pre-commit hooks run Gitleaks, Oxlint, Oxfmt, TypeScript, and Vitest on every commit. `commit-msg` and `pre-push` hooks strip and block AI attribution marks.
- **Gitleaks.** Gitleaks scans staged files and Git history for leaked API keys, tokens, and passwords. Run it with `pnpm secrets`.
- **Agent write hooks and env guards.** Claude and Codex run Ultracite on edits, while Antigravity and Pi run `scripts/lint-hook.mjs`. Claude and Codex hooks also block reads of production `.env` files.
- **GitHub Actions and branch protection.** Workflows run security scans, quality checks, and production builds on pull requests. Another workflow strips AI marks from pull request bodies.

### Optional backends and releases

- **Optional backend setup skills.** Pass `--backend` or run `mknext add <backend>` for `supabase`, `firebase`, `convex`, or `neon-drizzle`. `mknext` installs official-source setup skills in `.agents/skills/setup-<backend>/` and can launch `claude`, `codex`, or `agy`.
- **Changesets.** Changesets tracks version bumps and builds changelogs with `pnpm changeset`.
- **Vercel and Tailscale.** `mknext` writes `vercel.json` for your region and can add your Tailscale IP to `allowedDevOrigins`.

## Install

Run the installer:

```bash
installer=$(mktemp)
curl --proto '=https' --tlsv1.2 -fsSL https://raw.githubusercontent.com/oddsdefier/mknext/4fad3f0814cbce114c74a272720236c1784db06c/install.sh -o "$installer"
bash "$installer"
rm "$installer"
```

The installer clones the newest release tag. Git verifies the files.
It prints instructions when `~/.local/bin` is not on `PATH`.

Check the install:

```bash
~/.local/bin/mknext --version
~/.local/bin/mknext --help
```

Update an installed copy:

```bash
mknext update
```

`mknext update` fetches the newest release tag on GitHub.
It stops when that tag is already installed.
It keeps your current install folder.

Remove an installed copy:

```bash
mknext uninstall
```

`mknext uninstall` asks before deleting files. Pass `--yes` to skip the prompt.
It removes `mknext` files only and leaves generated apps alone.

Update an existing `mknext` app:

```bash
mknext sync
```

`sync` updates managed configs, workflows, hooks, and backend skills.
It installs missing required packages with `--save-exact` and keeps your existing versions.
It keeps your custom scripts and converts standard `cn` helpers to `cnfast`.
It saves backups in `.mknext-sync-backups/` and restores files if an update fails.
`sync` requires `.mknext` and supports `pnpm` projects only.
Use `mknext --migrate` for projects without `.mknext`.

## Create an app

Preview all 20 steps without writing files:

```bash
mknext my-app --dry-run --yes
```

Create an app:

```bash
mknext my-app --yes
```

Use another shadcn preset:

```bash
mknext my-app --preset PRESET_CODE --yes
```

The longer `mknext create --name my-app --yes` form also works.
Pass `--backend <supabase|firebase|convex|neon-drizzle>` or `--supabase` to add a backend setup skill.
Pass `--agent <claude|codex|agy>` to launch that coding agent right after creation, or choose interactively.
Add a backend skill later with `mknext add <supabase|firebase|convex|neon-drizzle>`.
Guided mode prompts for preset, region, backend, and agent in an interactive terminal.
`--yes` skips interactive prompts and uses your defaults.
The command stops if the target folder already exists.

## Migrate an existing project

Run these commands inside an existing npm or pnpm project:

```bash
mknext --migrate --dry-run
mknext --migrate
```

Migration replaces ESLint and Prettier with Oxlint, Ultracite, Landmines, local anti-slop rules, and Oxfmt.
It also wires agent write hooks for Claude, Codex, Antigravity, and Pi.
It converts standard `cn` helpers in `lib/utils.*` or `src/lib/utils.*` to `cnfast`.
Custom helpers and packages still referenced elsewhere stay untouched.
Oxfmt converts existing Prettier settings into `.oxfmtrc.json`.
Backups go to `.mknext-migrate-backups/`, and migration restores them if installation fails.

## Check an app

Run these commands inside a generated app:

```bash
mknext doctor
mknext ci
mknext audit
```

`doctor` checks Node.js, pnpm, Gitleaks, `.mknext`, and config values.
Pass `--update` to bump direct dependencies with exact versions under the release-age policy.

`ci` runs nine checks in parallel:

- Type-aware Oxlint
- Oxlint complexity check
- Oxfmt formatting check
- React Doctor
- Knip
- Vitest
- TypeScript
- `pnpm audit`
- Gitleaks

Pass `--ci github` to also run `pnpm run build` and check client bundles for leaks.

`audit` runs project security checks:

- Gitleaks scans Git history and local files for secrets.
- `pnpm audit` checks dependencies for known vulnerabilities.
- Git checks confirm no sensitive `.env*` or backend credential files are tracked.
- Client checks scan `'use client'` files for server secrets and server-only imports.
- Workflow checks verify least-privilege permissions in `.github/workflows`.
- Workspace checks enforce the 3-day release delay and trust policy in `pnpm-workspace.yaml`.
- Hook checks verify agent write-level lint hooks and production `.env` read guards.
- Safe-install checks inspect Socket.dev shell wrappers. Run `mknext audit --setup-safe-install` to add them.

The Claude environment guard runs by default.
It needs `jq` and `realpath`, plus `bwrap` and `socat` on Linux.
Set `MKNEXT_ENABLE_CLAUDE_GUARD=0` to disable it.

## Protect the GitHub repository

Generated apps ship a GitHub Actions CI workflow.
After its first run on GitHub, protect `main`:

```bash
./scripts/configure-main-protection.sh OWNER/REPOSITORY
```

See `docs/SECURITY.md` in the generated app for required checks and rules.

## Config

User config lives in `~/.config/mknext/config`.
Project config lives in `.mknext`.

Supported keys are:

- `ci`
- `mode`
- `preset`
- `region`
- `backend`
- `agent`

`mknext` reads settings in this order:

1. Command flags
2. Project config
3. User config
4. Built-in defaults

The defaults are:

```text
ci=local
mode=autonomous
preset=b67ek3WsVs
region=sin1
```

## Supply-chain rule

`create`, `sync`, and `migrate` run `pnpm add --save-exact`.
`pnpm` resolves mature, trusted versions and writes exact `X.Y.Z` numbers into `package.json`.
`pnpm-workspace.yaml` enforces four rules:

- `minimumReleaseAge: 4320` waits 3 days before installing new releases.
- `minimumReleaseAgeStrict: true` blocks installs when release age checks fail.
- `trustPolicy: no-downgrade` stops installs if a package loses publisher trust.
- `trustPolicyIgnoreAfter: 43200` skips trust checks on packages older than 30 days.

`mknext doctor --update` keeps these four rules intact.
Never bypass a release-age block.

## Version changes

The `mknext` repository tracks releases with Changesets.

Add a changeset:

```bash
pnpm changeset
```

Apply pending version bumps:

```bash
pnpm changeset:version
```

That script updates `package.json` and `VERSION`.
Pushing a new `VERSION` to `main` publishes the matching `vX.Y.Z` tag.
Read [Contributing](docs/CONTRIBUTING.md) for full release steps.

## More docs

- [Tooling guide](docs/TOOLING.md)
- [Agent guide](docs/mknext.md)
- [Specification](docs/SPEC.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Contributing](docs/CONTRIBUTING.md)
