---
"mknext": minor
---

Add `lib/resolve-safe-versions.mjs` to resolve the newest exact `X.Y.Z` version within each managed package's compatible range (`^`, `~`, or lockstep pairs for React, Tailwind CSS, and Oxlint) that passes `minimumReleaseAge` (honoring `minimumReleaseAgeExclude`) and `trustPolicy: no-downgrade` (`_npmUser.trustedPublisher` > `dist.attestations` > none within `trustPolicyIgnoreAfter`), while keeping `versions.env` as exact minimum-safe floors and offline fallbacks.
Wire safe version resolution into `mknext create` (resolving `shadcn` once for `init` and `eject`), `mknext sync` (preserving exact in-range versions already in `package.json`), and `mknext migrate`, updating generated `knip.json` `$schema` to the resolved `knip` version and skipping network lookups on `--dry-run`, `MKNEXT_PINNED=1`, or `npm_config_offline=true`.
Pass `PNPM_CONFIG_TRUST_POLICY=no-downgrade` and `PNPM_CONFIG_TRUST_POLICY_IGNORE_AFTER=43200` alongside the release-age settings on both `shadcn init` and `shadcn eject` in `mknext create`.
Pass `--save-exact` to `pnpm add` in `mknext create` and refresh `pnpm-lock.yaml` with `pnpm install --lockfile-only --ignore-scripts` after stripping `^`/`~` prefixes so `pnpm install --frozen-lockfile` succeeds immediately on a fresh app.
