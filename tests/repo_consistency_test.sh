#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root_dir"

# install.sh and update.sh clone the newest release tag. A hardcoded commit or
# checksum would go stale, because no release step writes one.
if grep -qE 'MKNEXT_RELEASE_REF|MKNEXT_SOURCE_SHA256' install.sh lib/commands/update.sh; then
  printf 'FAIL: a hardcoded release commit or checksum came back\n' >&2
  exit 1
fi

node scripts/sync-shared.mjs --check

if grep -rnE 'versions\.env|resolve-safe-versions|check-versions\.mjs|MKNEXT_PINNED' \
  bin/mknext install.sh lib docs README.md CONTEXT.md templates .github 2>/dev/null; then
  printf 'FAIL: stale version-pin reference found; mknext resolves exact versions natively via pnpm\n' >&2
  exit 1
fi

runtime_scripts=(bin/mknext install.sh)
while IFS= read -r script; do
  [[ -n "$script" ]] && runtime_scripts+=("$script")
done < <(find lib templates -type f -name '*.sh' | sort)

for script in "${runtime_scripts[@]}"; do
  if grep -nE '(^|[[:space:];|&`\(])rg[[:space:]]' "$script" | grep -vE '^[0-9]+:[[:space:]]*#' >&2; then
    printf 'FAIL: %s invokes rg; use grep in runtime scripts because rg is not a runtime dependency\n' "$script" >&2
    exit 1
  fi
  if grep -nE 'declare[[:space:]]+-A|\b(mapfile|readarray)\b|\$\{[A-Za-z0-9_]+(,,|\^\^)\}|&>>|\|&' "$script" | grep -vE '^[0-9]+:[[:space:]]*#' >&2; then
    printf 'FAIL: %s uses Bash 4+ syntax; runtime scripts must support macOS Bash 3.2\n' "$script" >&2
    exit 1
  fi
  if grep -nE '(^|[[:space:];|&])sed[[:space:]]+-i([[:space:]]|$)' "$script" | grep -vE '^[0-9]+:[[:space:]]*#' >&2; then
    printf 'FAIL: %s uses GNU sed -i without an extension; use sed -i.bak and remove the .bak file for macOS BSD sed\n' "$script" >&2
    exit 1
  fi
  if grep -nE '^[[:space:]]*local[[:space:]]+[A-Za-z0-9_]+=\$\(' "$script" >&2; then
    printf 'FAIL: %s declares and assigns local with command substitution (SC2155); declare local first\n' "$script" >&2
    exit 1
  fi
  if [[ "$script" != lib/config.sh ]] && grep -nE 'pnpm[[:space:]]+dlx[[:space:]]+shadcn' "$script" | grep -vE '^[0-9]+:[[:space:]]*#' >&2; then
    printf 'FAIL: %s invokes pnpm dlx shadcn directly; use mknext_run_shadcn_dlx in lib/config.sh so supply-chain env vars stay enforced\n' "$script" >&2
    exit 1
  fi
  if [[ "$script" != lib/config.sh ]] && grep -nE '(^|[[:space:];|&])pnpm[[:space:]]+add[[:space:]]' "$script" | grep -vE '^[0-9]+:[[:space:]]*#' >&2; then
    printf 'FAIL: %s invokes pnpm add directly; use mknext_pnpm_add in lib/config.sh so NODE_ENV=production never skips devDependencies\n' "$script" >&2
    exit 1
  fi
done

rg -q '^  macos:$' .github/workflows/ci.yml || {
  printf 'FAIL: repository CI does not test macOS\n' >&2
  exit 1
}
rg -q 'bash tests/real_scaffold_smoke.sh' .github/workflows/ci.yml || {
  printf 'FAIL: repository CI lacks a real scaffold smoke test\n' >&2
  exit 1
}
[[ -f tests/real_scaffold_smoke.sh ]] || {
  printf 'FAIL: real scaffold smoke test is missing\n' >&2
  exit 1
}

if command -v shellcheck >/dev/null 2>&1; then
  all_scripts=()
  while IFS= read -r script; do
    [[ -n "$script" ]] && all_scripts+=("$script")
  done < <(git ls-files '*.sh' bin/mknext)
  shellcheck --severity=warning --external-sources "${all_scripts[@]}" || {
    printf 'FAIL: shellcheck reported problems\n' >&2
    exit 1
  }
else
  printf 'SKIP: shellcheck is not installed\n'
fi

printf 'PASS: repository consistency, portability, and single-source checks pass\n'
