# Performance ledger

Each entry records the median and standard deviation across repeated runs on identical fixtures before and after one isolated change.
Run `pnpm test` to execute the regression budgets in `tests/performance_budget_test.sh`.

## Optimization ledger

| Change | Measurement | Variance | Verdict | Reason |
| --- | --- | --- | --- | --- |
| Prune excluded directories and batch `grep` at 250 files per call in `lib/commands/audit.sh` | On 500 source files and 10,000 `node_modules` files, median dropped from 2,306.8ms to 228.9ms, a 90.1% drop. On a small app, median dropped from 217.5ms to 176.8ms. | Standard deviation dropped from 31.8ms to 4.9ms. | kept | Skipping `node_modules` and batching files reduced `grep` calls from about 1,200 to at most 15. |
| Fetch packuments concurrently with a shared cache in `scripts/check-versions.mjs` | Across 20 tracked packages and 10 excludes on live npm, median dropped from 6,298.0ms to 3,026.9ms, a 51.9% drop. | Standard deviation was 102.2ms. | kept | Concurrent requests removed the 30-request serial chain and a duplicate 31.7MB `next` fetch. |
| Skip directory walks when `cnfast` is installed, precompile regexes, and read 32 files per batch in `lib/class-utilities.mjs` | On 500 source files with `cnfast` installed, median dropped from 143.5ms to 52.0ms. On legacy migration, median dropped from 137.6ms to 93.5ms. | Standard deviation dropped from 10.4ms to 5.7ms. | kept | Normal `sync` skips full repository scans and legacy migration runs in half the JavaScript time. |
| Add a shell fast path in `lib/config.sh` for pinned and offline runs | On a small pinned app, `sync` median dropped from 869.7ms to 797.8ms, an 8.3% drop. | Standard deviation dropped from 22.2ms to 16.0ms. | kept | The shell fast path avoided one Node.js startup when exact versions were already pinned. |
| Add a canonical shell fast path in `lib/codex-guard.sh` for lint-only `.codex/hooks.json` | On a small app, `audit` median dropped from 176.8ms to 147.7ms and `sync` median dropped from 797.8ms to 741.6ms. | Standard deviation was 6.0ms for `audit` and 9.8ms for `sync`. | kept | Default `.codex/hooks.json` files skip Node.js startup while custom files still parse in Node.js. |
| Merge `knip.json`, schema, and `package.json` updates, combine prechecks, cache backup paths, and replace `dirname` forks in `lib/commands/sync.sh` and `lib/update-package.mjs` | On a small app, `sync` median dropped from 741.6ms to 352.7ms, a 52.4% drop. On 500 source files and 10,000 `node_modules` files, median dropped from 947.1ms to 347.7ms, a 63.3% drop. | Standard deviation was 2.8ms on a small app and 12.4ms on a large app. | kept | This cut Node.js starts from 8 to 3 and removed about 120 `grep`, `dirname`, and `mkdir` forks. |
| Replace deterministic backend package installs with agent setup skills in `lib/commands/create.sh` and `lib/backends.sh` | On `create --backend`, `pnpm add` calls dropped from 4 to 2. | Standard deviation was 17.6ms on fake `pnpm`. | kept | Removing backend SDK installs from `create` keeps project creation backend-agnostic. |
| Use a single-pass `grep` and bash substitution for `NEXT_PUBLIC_FIREBASE_API_KEY` in `lib/commands/audit.sh` | On 500 source files with a Firebase public key, 10,000 `node_modules` files, and `.next/static`, `audit` median dropped from 245.9ms to 188.2ms, a 23.5% drop. | Standard deviation dropped from 33.4ms to 2.1ms. | kept | Single-pass matching removed a second full-batch `grep` and a `sed` subprocess. |
| Add a shell fast path in `update_knip_schema` in `lib/config.sh` | Step 12 of `create` dropped from 61.7ms to 2.4ms, a 96.1% drop. | Measured on a single step trace. | kept | Skipping Node.js when `knip.json` already matches saves one runtime startup. |
| Replace `dirname` and `mkdir -p` forks in `copy_template_file` in `lib/commands/create.sh` | On fake `pnpm`, `create` median dropped from 603.7ms to 443.8ms, a 26.5% drop from 603.7ms and a 32.1% drop from 653.2ms. | Standard deviation dropped from 29.7ms to 28.2ms. | kept | Bash parameter expansion removed about 50 subprocess forks across 28 template copies. |
| Install agent backend skills directly in `lib/backends.sh` | On a small app, `mknext add firebase` median is 46.7ms. | Standard deviation is 0.6ms. | kept | Copying two Markdown files avoids both `pnpm install` and Node.js startup. |
| Remove `versions.env`, `lib/resolve-safe-versions.mjs`, and `scripts/check-versions.mjs` and resolve exact versions with `pnpm add --save-exact` | Removed about 2.6 seconds and 114MB of live npm packument downloads from `create`, `sync`, and `migrate`. On 500 source files and 10,000 `node_modules` files, `sync` median is 353.0ms and `audit` median is 189.0ms. On a small app, `audit` median is 121.1ms. | Standard deviation is 7.5ms for large `sync`, 4.3ms for large `audit`, and 0.9ms for small `audit`. | kept | Letting `pnpm` resolve packages under `pnpm-workspace.yaml` removes custom registry fetches and manual pin bumps while keeping exact `X.Y.Z` versions. |
| Optimize the in-memory filter loop in `lib/resolve-safe-versions.mjs` | In-memory CPU time across 35 packuments was 71.0ms out of 2,629ms total, while network I/O and `JSON.parse` took 97.3% of the time. | Standard deviation was 56.3ms. | skipped | The gain sat inside network variance, and the file was later deleted. |
| Replace the `node -e` semver check in `lib/commands/doctor.sh` | Total `doctor` median is 71.3ms. | Standard deviation is 4.8ms. | skipped | The command finishes in under 75ms and is not a bottleneck. |

## Regression budgets

`tests/performance_budget_test.sh` enforces four limits during `pnpm test`:

- `mknext audit` runs at most 15 `grep` calls on 300 source files and skips `node_modules`.
- `mknext sync` starts at most 3 Node.js processes with or without a backend skill.
- `planClassUtilities` performs 0 directory walks when `cnfast` is already in `dependencies`.
- `mknext create --backend <name>` runs 2 `pnpm add` calls.
