---
"mknext": minor
---

Pin `ultracite` `8.3.2` and bump `@interfere/landmines` to `0.1.1` in `versions.env`, root `package.json`, `lib/oxlint.mjs`, and `mknext create`.
Raise the Node.js requirement to `^22.22.2 || >=24.15.0` (`NODE_MIN_VERSION=22.22.2`) and validate full semver in `mknext doctor`.
Extend Ultracite `core`, `react`, `next`, and `vitest` presets before `@cloudflare/oxlint-config` in `templates/oxlint.config.ts`, preserving existing rule options, severities, curated exclusions, TS-only overrides, and non-weakened `oxlint.audit.config.ts` rules.
Add `check` (`ultracite check`), `fix` (`ultracite fix`), and `lint:doctor` (`ultracite doctor`) scripts to generated apps while preserving custom user scripts during `mknext sync` and keeping `.oxfmtrc.json` unchanged.
Merge Ultracite's `PostToolUse` write hook (`pnpm exec ultracite fix --hook`) idempotently for existing `.claude/` and `.codex/` configs and ignore `/.claude/settings.local.json`.
