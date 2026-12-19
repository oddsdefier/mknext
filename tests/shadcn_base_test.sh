#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

chmod +x "$root_dir/tests/fakes/pnpm"
check_log="$test_dir/checks.log"
shadcn_env_log="$test_dir/shadcn-env.log"
: >"$check_log"
: >"$shadcn_env_log"
mkdir -p "$test_dir/home/.config/mknext"
printf 'preset=userPreset456\n' >"$test_dir/home/.config/mknext/config"

MKNEXT_CHECK_LOG="$check_log" \
  MKNEXT_SHADCN_ENV_LOG="$shadcn_env_log" \
  MKNEXT_FAKE_CREATE_LOCK=1 \
  HOME="$test_dir/home" \
  PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/app" --preset customPreset123 --yes --quiet

rg -q '^init no-downgrade 43200$' "$shadcn_env_log"
rg -q '^eject no-downgrade 43200$' "$shadcn_env_log"
rg -q '^pnpm add --save-exact class-variance-authority ' "$check_log"
rg -q '^pnpm add --save-dev --save-exact @changesets/cli ' "$check_log"

rg -q '^pnpm dlx shadcn@latest init --preset customPreset123 --template next --name app\.mknext\.[A-Za-z0-9]+ --yes$' "$check_log"
rg -q '^pnpm dlx shadcn@latest eject --yes$' "$check_log" || {
  printf 'FAIL: create retains the vulnerable shadcn CLI dependency\n' >&2
  exit 1
}
node --input-type=module - "$test_dir/app/package.json" <<'NODE'
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const pkg = JSON.parse(readFileSync(process.argv[2], 'utf8'));
assert.equal(pkg.name, 'app');
assert.equal(pkg.dependencies?.shadcn, undefined);
assert.equal(pkg.devDependencies?.shadcn, undefined);
assert.equal(pkg.dependencies?.cn, undefined);
assert.equal(pkg.devDependencies?.cn, undefined);
for (const group of [pkg.dependencies, pkg.devDependencies]) {
  for (const [name, version] of Object.entries(group ?? {})) {
    assert.match(version, /^\d+\.\d+\.\d+$/, `expected exact semver for ${name}, got ${version}`);
  }
}
NODE
if rg -q '^pnpm dlx create-next-app@' "$check_log"; then
  printf 'FAIL: create still calls create-next-app\n' >&2
  exit 1
fi
rg -q '^preset=customPreset123$' "$test_dir/app/.mknext"
rg -q '"style":"base-nova"' "$test_dir/app/components.json"
rg -q '"iconLibrary":"hugeicons"' "$test_dir/app/components.json"
rg -q 'import type \{ VariantProps \} from "class-variance-authority"' "$test_dir/app/components/ui/button.tsx"
rg -q 'import \{ cn \} from "@/lib/utils"' "$test_dir/app/components/ui/button.tsx"
if rg -q 'from ["'\'']cn["'\'']' "$test_dir/app/components/ui/button.tsx"; then
  printf 'FAIL: button.tsx still imports cn from the cn package\n' >&2
  exit 1
fi
[[ "$(git -C "$test_dir/app" config --local --get core.hooksPath)" == '.husky/_' ]] || {
  printf 'FAIL: create did not initialize husky core.hooksPath\n' >&2
  exit 1
}

MKNEXT_CHECK_LOG="$check_log" \
  HOME="$test_dir/home" \
  PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/config-app" --yes --quiet

rg -q '^pnpm dlx shadcn@latest init --preset userPreset456 --template next --name config-app\.mknext\.[A-Za-z0-9]+ --yes$' "$check_log"
rg -q '^preset=userPreset456$' "$test_dir/config-app/.mknext"

if MKNEXT_FAKE_SHADCN_EJECT_FAIL=1 \
  PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/eject-failed" --yes --quiet; then
  printf 'FAIL: create accepted a shadcn eject failure\n' >&2
  exit 1
fi
[[ ! -e "$test_dir/eject-failed" ]]
if compgen -G "$test_dir/eject-failed.mknext.*" >/dev/null; then
  printf 'FAIL: create left files after a shadcn eject failure\n' >&2
  exit 1
fi

printf 'PASS: shadcn scaffolds the app with the configured preset\n'
