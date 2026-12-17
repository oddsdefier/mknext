#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export MKNEXT_PINNED=1
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
mkdir -p "$test_dir/app/lib"
printf 'mode=autonomous\n' >"$test_dir/app/.mknext"
printf '%s\n' '{"private":true,"type":"module","scripts":{"build":"next build --webpack","prepare":"husky && node prepare.js"},"dependencies":{"cn":"0.4.0","other":"^1.0.0"}}' >"$test_dir/app/package.json"
printf "export { cn } from 'cn';\n" >"$test_dir/app/lib/utils.ts"
printf 'original lock\n' >"$test_dir/app/pnpm-lock.yaml"
cp "$test_dir/app/package.json" "$test_dir/package.before.json"
cp "$test_dir/app/lib/utils.ts" "$test_dir/utils.before.ts"

(
  cd "$test_dir/app"
  MKNEXT_ENABLE_CLAUDE_GUARD=0 MKNEXT_CHECK_LOG="$test_dir/checks.log" \
    PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet
)
node --input-type=module - "$test_dir/app" <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const app = process.argv[2];
const data = JSON.parse(await readFile(`${app}/package.json`, 'utf8'));
assert.equal(await readFile(`${app}/lib/utils.ts`, 'utf8'), "export { cn } from 'cnfast';\n");
assert.equal(data.dependencies.cnfast, '0.2.0');
assert.ok(!data.dependencies.cn);
assert.equal(data.dependencies.other, '^1.0.0');
assert.equal(data.scripts.build, 'next build --webpack');
assert.equal(data.scripts.prepare, 'husky && node prepare.js');
NODE
rg -q '^pnpm install --no-frozen-lockfile --no-prod$' "$test_dir/checks.log"

cp "$test_dir/package.before.json" "$test_dir/app/package.json"
cp "$test_dir/utils.before.ts" "$test_dir/app/lib/utils.ts"
printf 'custom lint config\n' >"$test_dir/app/oxlint.config.ts"
(
  cd "$test_dir/app"
  if MKNEXT_ENABLE_CLAUDE_GUARD=0 MKNEXT_FAKE_PNPM_INSTALL_FAIL=1 MKNEXT_FAKE_PNPM_CHANGE_LOCK=1 \
    PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet; then
    printf 'FAIL: sync accepted an installation failure\n' >&2
    exit 1
  fi
)
cmp -s "$test_dir/package.before.json" "$test_dir/app/package.json"
cmp -s "$test_dir/utils.before.ts" "$test_dir/app/lib/utils.ts"
rg -q '^original lock$' "$test_dir/app/pnpm-lock.yaml"
rg -q '^custom lint config$' "$test_dir/app/oxlint.config.ts"

cat >"$test_dir/app/lib/utils.ts" <<'TS'
import { clsx } from 'clsx';
import { twMerge } from 'tailwind-merge';
export const cn = (...values) => twMerge(clsx(values, 'custom'));
export const extra = true;
TS
cp "$test_dir/app/lib/utils.ts" "$test_dir/custom.before.ts"
mkdir -p "$test_dir/app/app" "$test_dir/app/node_modules/.bin"
printf 'unformatted source\n' >"$test_dir/app/app/page.tsx"
cat >"$test_dir/app/node_modules/.bin/oxfmt" <<'FORMAT'
#!/usr/bin/env bash
for argument in "$@"; do
  if [[ "$argument" == . ]]; then
    printf 'changed source\n' >app/page.tsx
  fi
done
FORMAT
chmod +x "$test_dir/app/node_modules/.bin/oxfmt"
printf '%s\n' '{"dependencies":{"clsx":"^2.1.1","tailwind-merge":"^3.6.0"}}' >"$test_dir/app/package.json"
(
  cd "$test_dir/app"
  MKNEXT_ENABLE_CLAUDE_GUARD=0 PATH="$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" sync --quiet
)
cmp -s "$test_dir/custom.before.ts" "$test_dir/app/lib/utils.ts"
rg -q '^unformatted source$' "$test_dir/app/app/page.tsx"
node --input-type=module - "$test_dir/app/package.json" <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const data = JSON.parse(await readFile(process.argv[2], 'utf8'));
assert.equal(data.dependencies.clsx, '^2.1.1');
assert.equal(data.dependencies['tailwind-merge'], '^3.6.0');
assert.ok(!data.dependencies.cnfast);
NODE

printf '%s\n' '{"packageManager":"npm@11.0.0"}' >"$test_dir/app/package.json"
cp "$test_dir/app/package.json" "$test_dir/npm.before.json"
printf 'keep npm lint config\n' >"$test_dir/app/oxlint.config.ts"
(
  cd "$test_dir/app"
  if MKNEXT_ENABLE_CLAUDE_GUARD=0 PATH="$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" sync --quiet >"$test_dir/npm.log" 2>&1; then
    printf 'FAIL: sync accepted an npm project\n' >&2
    exit 1
  fi
)
cmp -s "$test_dir/npm.before.json" "$test_dir/app/package.json"
rg -q '^keep npm lint config$' "$test_dir/app/oxlint.config.ts"
rg -q 'sync supports pnpm projects' "$test_dir/npm.log"

printf 'PASS: sync migrates the managed helper and installs dependencies\n'
