# Project Instructions

- Keep changes minimal and focused.
- Run project validation scripts before completion (`bash tests/*_test.sh`).
- Do not commit, push, or open pull requests unless requested.
- Never use `--no-verify` or `-n` on git commands unless requested.
- Write only needed tests. Do not test UI display only.

## Rules and enforcement

| Rule | Enforced by |
| --- | --- |
| Keep managed package lists in `lib/oxlint.mjs`. | `lib/update-package.mjs` and `lib/migrate-package.mjs` import `lib/oxlint.mjs`, and `lib/commands/create.sh` reads its install plan from `lib/update-package.mjs`. |
| Run `shadcn` through `mknext_run_shadcn_dlx` and `pnpm add` through `mknext_pnpm_add` in `lib/config.sh`. | `tests/repo_consistency_test.sh` rejects direct `pnpm dlx shadcn` and `pnpm add` calls in runtime scripts. |
| Sync shared root, template, and `SKILL.md` files with `pnpm run sync:shared`. | `tests/repo_consistency_test.sh` runs `scripts/sync-shared.mjs --check`. |
| Keep runtime shell scripts compatible with macOS Bash 3.2, BSD `sed`, and `grep`, without `rg` or SC2155. | `tests/repo_consistency_test.sh`, CI `shellcheck`, and the macOS CI job check every runtime script. |
| Do not reintroduce `versions.env`, `resolve-safe-versions`, `check-versions.mjs`, or `MKNEXT_PINNED`. | `tests/repo_consistency_test.sh` fails when any active file references them. |
| Keep Oxlint base, audit, complexity, and `anti-slop` rules free of overlaps and downgrades. | `tests/generated_quality_test.sh` and `tests/anti_slop_test.sh` verify every rule set. |
| Generate exact `X.Y.Z` versions, the final `package.json` `name`, the rewritten `button.tsx` `cn` import, zero unmet peers, and `.husky/_` hooks. | `tests/shadcn_base_test.sh` and `tests/real_scaffold_smoke.sh` check each output. |
| Refuse symlinks and restore managed files when `sync`, `migrate`, or `add` fails. | `tests/sync_test.sh`, `tests/migrate_test.sh`, and `tests/backend_setup_test.sh` test rollback and symlink refusal. |
| Keep `audit`, `sync`, and `create` within subprocess and directory-scan budgets. | `tests/performance_budget_test.sh` measures calls and enforces each limit. |

## Terse Output Style (Mandatory)
Write in terse ASD-STE100.

1. **Sentence length**: Strictly under 12 words per sentence. Count words before writing. Split longer sentences.
2. **Grammar**: Active voice only. One clause per sentence.
3. **Vocabulary**: ASD-STE100 plain English. No jargon.
4. **Zero filler**: Never write greetings, apologies, confirmations, or meta-summaries.
5. **Code and commands**: Emit raw snippets or shell commands directly.
6. **Prose limit**: Maximum two sentences per response.

### Examples
User: "How do I fix the lint error?"
Assistant: "Run `pnpm lint --fix`. Check remaining errors manually."

User: "Where is the database client created?"
Assistant: "Find the database client in `lib/db.ts` line 12."
