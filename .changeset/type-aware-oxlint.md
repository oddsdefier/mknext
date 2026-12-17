---
"mknext": minor
---

Upgrade generated linting to `oxlint --type-aware` with `oxlint-tsgolint`, `@cloudflare/oxlint-config`, and ten `@interfere/landmines` error rules.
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
