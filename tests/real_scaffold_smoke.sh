#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

MKNEXT_ENABLE_CLAUDE_GUARD=0 \
  "$root_dir/bin/mknext" create --name "$test_dir/real-app" --yes --quiet

cd "$test_dir/real-app"
[[ "$(git config --local --get core.hooksPath)" == '.husky/_' ]] || {
  printf 'FAIL: create did not initialize husky core.hooksPath\n' >&2
  exit 1
}
node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const data = JSON.parse(await readFile('package.json', 'utf8'));
assert.equal(data.name, 'real-app');
for (const forbidden of ['cn', 'clsx', 'tailwind-merge', 'shadcn']) {
  assert.equal(data.dependencies?.[forbidden], undefined, `unexpected dependency ${forbidden}`);
  assert.equal(data.devDependencies?.[forbidden], undefined, `unexpected devDependency ${forbidden}`);
}
for (const group of [data.dependencies, data.devDependencies]) {
  for (const [name, version] of Object.entries(group ?? {})) {
    assert.match(version, /^\d+\.\d+\.\d+$/, `expected exact semver for ${name}, got ${version}`);
  }
}
NODE
pnpm peers check
pnpm install --frozen-lockfile
cp app/page.tsx "$test_dir/page.before.tsx"
node --input-type=module <<'NODE'
import { readFile, writeFile } from 'node:fs/promises';
const data = JSON.parse(await readFile('package.json', 'utf8'));
delete data.dependencies.cnfast;
data.dependencies.clsx = '2.1.1';
data.dependencies['tailwind-merge'] = '3.6.0';
await writeFile('package.json', `${JSON.stringify(data, null, 2)}\n`);
NODE
cat >lib/utils.ts <<'TS'
import { clsx, type ClassValue } from 'clsx';
import { twMerge } from 'tailwind-merge';
export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}
TS
MKNEXT_ENABLE_CLAUDE_GUARD=0 "$root_dir/bin/mknext" sync --quiet
cmp -s "$test_dir/page.before.tsx" app/page.tsx
pnpm install --frozen-lockfile
node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { cn } from './lib/utils.ts';
const data = JSON.parse(await readFile('package.json', 'utf8'));
const cnfastMatch = /^(\d+)\.(\d+)\.(\d+)$/.exec(data.dependencies.cnfast ?? '');
assert.ok(cnfastMatch, `cnfast must be exact semver: ${data.dependencies.cnfast}`);
assert.ok(!data.dependencies.clsx);
assert.ok(!data.dependencies['tailwind-merge']);
assert.equal(cn('p-2', false && 'hidden', ['p-4']), 'p-4');
NODE
pnpm audit
node -e "const p=require('./package.json'); if (p.dependencies?.shadcn || p.devDependencies?.shadcn) process.exit(1)"
pnpm typecheck
pnpm lint
pnpm check
pnpm lint:doctor
pnpm lint:audit
pnpm lint:audit:app
pnpm lint:complexity
pnpm format
pnpm run doctor
pnpm knip
pnpm test:run
pnpm build

printf 'PASS: real scaffold and sync pass generated quality checks\n'
