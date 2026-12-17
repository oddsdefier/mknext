#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

chmod +x "$root_dir/tests/fakes/corepack" "$root_dir/tests/fakes/pnpm"

PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/app" --yes --quiet

node --input-type=module - "$test_dir/app" <<'NODE'
import { readFile } from 'node:fs/promises';
import path from 'node:path';

const appDirectory = process.argv[2];
const packageData = JSON.parse(await readFile(path.join(appDirectory, 'package.json'), 'utf8'));
const tsconfig = JSON.parse(await readFile(path.join(appDirectory, 'tsconfig.json'), 'utf8'));
const doctorConfig = await readFile(path.join(appDirectory, 'doctor.config.ts'), 'utf8');
const knipConfig = JSON.parse(await readFile(path.join(appDirectory, 'knip.json'), 'utf8'));
const oxfmtConfig = JSON.parse(await readFile(path.join(appDirectory, '.oxfmtrc.json'), 'utf8'));
const utils = await readFile(path.join(appDirectory, 'lib/utils.ts'), 'utf8');
const page = await readFile(path.join(appDirectory, 'app/page.tsx'), 'utf8');
const layout = await readFile(path.join(appDirectory, 'app/layout.tsx'), 'utf8');
const gitignore = await readFile(path.join(appDirectory, '.gitignore'), 'utf8');
const agents = await readFile(path.join(appDirectory, 'AGENTS.md'), 'utf8');
const context = await readFile(path.join(appDirectory, 'CONTEXT.md'), 'utf8');

if (packageData.scripts.lint !== 'oxlint --type-aware') throw new Error('missing type-aware lint');
for (const name of ['lint:audit', 'lint:audit:app']) {
  if (!packageData.scripts[name]?.startsWith('oxlint --type-aware -c oxlint.audit.config.ts')) throw new Error(name);
}
await readFile(path.join(appDirectory, 'oxlint.audit.config.ts'));
for (const name of ['oxlint', '@oxlint/plugins', 'oxlint-tsgolint', '@cloudflare/oxlint-config', '@interfere/landmines']) {
  if (!packageData.devDependencies[name]) throw new Error(`Missing ${name}`);
}
if (packageData.scripts.typecheck !== 'next typegen && tsc --noEmit') {
  throw new Error('typecheck does not generate Next.js types');
}
if (packageData.type !== 'module') throw new Error('generated app does not use ES modules');
for (const dependencyGroup of [packageData.dependencies, packageData.devDependencies]) {
  for (const [dependency, version] of Object.entries(dependencyGroup ?? {})) {
    if (/^[~^*]/.test(version)) throw new Error(`${dependency} has a floating version`);
  }
}
if (packageData.engines?.node !== '^22.18.0 || >=24.0.0') throw new Error('generated app does not declare Node.js support');
if (tsconfig.compilerOptions.allowImportingTsExtensions !== true) {
  throw new Error('TypeScript does not allow tool source imports');
}
if (!layout.includes('export const metadata')) {
  throw new Error('root layout has no metadata for search previews');
}
if (!layout.includes(`title: '${path.basename(appDirectory)}'`)) {
  throw new Error('root layout metadata does not use the project name');
}
if (doctorConfig.includes("from 'react-doctor'")) {
  throw new Error('React Doctor config uses a missing run-time export');
}
if (packageData.devDependencies.knip !== '6.56.0') throw new Error('Knip is not pinned');
if (packageData.scripts.knip !== 'knip') throw new Error('Knip command is missing');
if (oxfmtConfig.sortTailwindcss.stylesheet !== './app/globals.css') {
  throw new Error('Oxfmt does not use the Tailwind CSS v4 stylesheet');
}
if (JSON.stringify(oxfmtConfig.sortTailwindcss.functions) !== JSON.stringify(['cn', 'cva'])) {
  throw new Error('Oxfmt does not sort classes in project class helpers');
}
if (packageData.dependencies.cnfast !== '0.2.0') throw new Error('cnfast is not pinned');
for (const dependency of ['cn', 'clsx', 'tailwind-merge']) {
  if (dependency in packageData.dependencies || dependency in packageData.devDependencies) {
    throw new Error(`${dependency} was not replaced by cnfast`);
  }
}
if (packageData.devDependencies['react-grab'] !== '0.2.0') {
  throw new Error('React Grab is not a pinned dev dependency');
}
if (utils !== "export { cn } from 'cnfast';\n") throw new Error('the cn utility does not use cnfast');
if (!knipConfig.ignoreBinaries.includes('mknext')) throw new Error('Knip config is missing');
if (knipConfig.ignoreExportsUsedInFile !== true) {
  throw new Error('Knip reports shadcn variants that are used in their own files');
}
if (JSON.stringify(knipConfig.ignoreDependencies) !== JSON.stringify([
  '@hugeicons/core-free-icons',
  '@hugeicons/react',
  'react-grab',
])) {
  throw new Error('Knip does not match the unused Hugeicons preset packages');
}
if (!gitignore.includes('node_modules')) throw new Error('generated .gitignore is missing');
for (const heading of ['## Design', '## Debugging', '## Review', '## Completion report']) {
  if (!agents.includes(heading)) throw new Error(`AGENTS.md lacks ${heading}`);
}
if (!context.includes('# Project context')) throw new Error('CONTEXT.md is missing');
if (gitignore.includes('/docs/**')) throw new Error('generated app ignores project documentation');
if (page !== 'export default function Page() { return <main>Hello</main>; }\n') {
  throw new Error('generated app was not formatted');
}
NODE

# Use the repository's pinned linter with the generated package scripts.
ln -s "$root_dir/node_modules" "$test_dir/node_modules"
(
  cd "$test_dir/app"
  node --run lint -- oxlint.config.ts oxlint.audit.config.ts oxlint.complexity.config.ts
  node --run lint -- --print-config >"$test_dir/base.json"
  node --run lint:complexity -- --print-config >"$test_dir/complexity.json"
  node --run lint:audit -- --print-config >"$test_dir/audit.json"
)
node --input-type=module - "$test_dir" <<'NODE'
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const readConfig = name => JSON.parse(readFileSync(process.argv[2] + '/' + name + '.json', 'utf8'));
const base = readConfig('base');
const audit = readConfig('audit');
const complexity = readConfig('complexity');
assert.deepEqual(Object.entries(complexity.rules).filter(([, value]) => value !== 'allow'), [
  ['complexity', ['warn', { max: 15 }]],
]);
assert.deepEqual(complexity.ignorePatterns, base.ignorePatterns);
const testScope = config => config.overrides.find(override => override.rules.complexity === 'allow')?.files;
assert.ok(testScope(base));
assert.deepEqual(testScope(complexity), testScope(base));
assert.equal(base.rules['no-shadow'], 'warn');
assert.equal(base.rules['import/no-relative-parent-imports'], 'warn');
const scripts = base.overrides.find(override => override.files.includes('scripts/**'));
assert.equal(scripts?.rules['import/no-relative-parent-imports'], 'allow');
assert.equal(audit.rules['unicorn/prefer-array-find'], 'allow');
assert.equal(audit.rules['typescript/prefer-find'], 'warn');
for (const profile of [base, audit]) {
  assert.equal(profile.rules['typescript/no-import-type-side-effects'], 'allow');
  assert.deepEqual(profile.rules['import/consistent-type-specifier-style'], ['deny', 'prefer-top-level']);
  const tsOverride = profile.overrides.find(
    override => override.files.includes('**/*.{ts,tsx,mts,cts}') && 'typescript/no-implied-eval' in override.rules,
  );
  assert.equal(profile.rules['no-implied-eval'], 'deny');
  assert.equal(profile.rules['prefer-promise-reject-errors'], 'deny');
  assert.equal(tsOverride?.rules['no-implied-eval'], 'allow');
  assert.equal(tsOverride?.rules['prefer-promise-reject-errors'], 'allow');
  assert.equal(tsOverride?.rules['typescript/no-implied-eval'], 'deny');
  assert.equal(tsOverride?.rules['typescript/prefer-promise-reject-errors'], 'deny');
}
assert.deepEqual(base.rules['jsx_a11y/alt-text'], ['deny', { img: ['Image'] }]);
assert.equal(base.rules['typescript/prefer-namespace-keyword'], 'allow');
assert.equal(audit.rules['typescript/no-implied-eval'], 'allow');
assert.equal(audit.rules['typescript/prefer-promise-reject-errors'], 'allow');
assert.deepEqual(
  Object.entries(audit.rules).filter(([name, value]) => name.startsWith('vitest/') && value !== 'allow'),
  [],
);
const auditTestOverride = audit.overrides.find(
  override => JSON.stringify(override.files) === JSON.stringify(testScope(base)) && 'vitest/expect-expect' in override.rules,
);
assert.equal(auditTestOverride?.rules['vitest/expect-expect'], 'warn');
assert.deepEqual(auditTestOverride?.rules['vitest/valid-expect'], ['warn', { maxArgs: 2 }]);
assert.equal(audit.rules['nextjs/no-page-custom-font'], 'allow');
NODE

cmp -s "$root_dir/templates/.gitignore" "$test_dir/app/.gitignore"
rg -q '^/test/$' "$root_dir/.gitignore"
rg -q '^/plans/$' "$test_dir/app/.gitignore"
rg -q '^/spec/$' "$test_dir/app/.gitignore"
[[ -f "$test_dir/app/CONTEXT.md" ]]

PATH="$root_dir/node_modules/.bin:$PATH" node "$root_dir/tests/generated_lint.mjs" "$test_dir/app"

printf 'PASS: generated app quality checks can run\n'
