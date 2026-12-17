#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export MKNEXT_PINNED=1
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
mkdir -p "$test_dir/app/src/lib"
printf '%s\n' '{"name":"existing-app","private":true,"dependencies":{"clsx":"2.1.1","tailwind-merge":"3.6.0"},"devDependencies":{"eslint":"9.39.0"}}' >"$test_dir/app/package.json"
cat >"$test_dir/app/src/lib/utils.ts" <<'TS'
import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}
TS
printf "export { clsx } from 'clsx';\n" >"$test_dir/app/src/other.ts"
cp "$test_dir/app/src/lib/utils.ts" "$test_dir/utils.before.ts"
cp -R "$test_dir/app" "$test_dir/failure"
cp "$test_dir/app/package.json" "$test_dir/package.before.json"
(
  cd "$test_dir/app"
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" migrate --dry-run --quiet
)
cmp -s "$test_dir/utils.before.ts" "$test_dir/app/src/lib/utils.ts"
(
  cd "$test_dir/app"
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" migrate --quiet
)
node --input-type=module - "$test_dir/app" <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const app = process.argv[2];
const data = JSON.parse(await readFile(`${app}/package.json`, 'utf8'));
assert.equal(await readFile(`${app}/src/lib/utils.ts`, 'utf8'), "export { cn } from 'cnfast';\n");
assert.equal(data.dependencies.cnfast, '0.2.0');
assert.equal(data.dependencies.clsx, '2.1.1');
assert.ok(!data.dependencies['tailwind-merge']);
assert.equal(await readFile(`${app}/src/other.ts`, 'utf8'), "export { clsx } from 'clsx';\n");
NODE
backup=$(find "$test_dir/app/.mknext-migrate-backups" -mindepth 1 -maxdepth 1 -type d)
cmp -s "$test_dir/utils.before.ts" "$backup/src/lib/utils.ts"

(
  cd "$test_dir/failure"
  if MKNEXT_FAKE_OXFMT_FAIL=1 PATH="$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" migrate --quiet; then
    printf 'FAIL: migration accepted a formatter failure\n' >&2
    exit 1
  fi
)
cmp -s "$test_dir/utils.before.ts" "$test_dir/failure/src/lib/utils.ts"
cmp -s "$test_dir/package.before.json" "$test_dir/failure/package.json"

printf 'PASS: migration updates standard class helpers and keeps other imports\n'
