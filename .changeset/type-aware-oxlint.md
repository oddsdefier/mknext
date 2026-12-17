---
"mknext": minor
---

Upgrade generated linting to `oxlint --type-aware` with `oxlint-tsgolint`, `@cloudflare/oxlint-config`, and ten `@interfere/landmines` error rules.
Add `oxlint.audit.config.ts` with filtered `lint:audit` and `lint:audit:app` scripts.
Replace 10 local `anti-slop` rules with `no-ai-prose-tells` and `no-utc-today-slice`, keeping 7 rules total including `no-module-mocking` with `const` alias tracing.
Keep `complexity` as an error above 20 outside tests, warn above 300 lines per function, add a `scripts/**` override, and adjust warning severities.
Run only the `complexity` rule (warning above 15) in `oxlint.complexity.config.ts`, reusing `ignorePatterns` and complexity-disabled overrides from `oxlint.config.ts`.
Update `mknext ci` to run `oxlint --type-aware`, `mknext sync` to upgrade default `oxlint .` scripts, and `mknext migrate` to install the new stack when no Oxlint config exists.
Raise required Node.js from `>=22` to `^22.18.0 || >=24.0.0` in `mknext`, generated apps, and `mknext doctor`, and switch generated GitHub CI to Node 24 with `typecheck` before `lint`.
Exclude `.mknext-sync-backups` and `.mknext-migrate-backups` from generated `tsconfig.json` and `.oxfmtrc.json`, and adjust generated shadcn `button.tsx` and `theme-provider.tsx` for the new rules.
