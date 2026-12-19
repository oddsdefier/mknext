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
if (packageData.scripts.check !== 'ultracite check') throw new Error('missing ultracite check script');
if (packageData.scripts.fix !== 'ultracite fix') throw new Error('missing ultracite fix script');
if (packageData.scripts['lint:doctor'] !== 'ultracite doctor') throw new Error('missing ultracite doctor script');
for (const name of ['lint:audit', 'lint:audit:app']) {
  if (!packageData.scripts[name]?.startsWith('oxlint --type-aware -c oxlint.audit.config.ts')) throw new Error(name);
}
await readFile(path.join(appDirectory, 'oxlint.audit.config.ts'));
for (const name of ['oxlint', '@oxlint/plugins', 'oxlint-tsgolint', '@cloudflare/oxlint-config', '@interfere/landmines', 'ultracite']) {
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
if (packageData.engines?.node !== '^22.22.2 || >=24.15.0') throw new Error('generated app does not declare Node.js support');
if (tsconfig.compilerOptions.allowImportingTsExtensions !== true) {
  throw new Error('TypeScript does not allow tool source imports');
}
if (tsconfig.compilerOptions.target !== 'ES2022') throw new Error('tsconfig target should be ES2022');
for (const flag of [
  'noUncheckedIndexedAccess',
  'verbatimModuleSyntax',
  'noImplicitOverride',
  'noFallthroughCasesInSwitch',
  'erasableSyntaxOnly',
]) {
  if (tsconfig.compilerOptions[flag] !== true) throw new Error(`tsconfig missing ${flag}`);
}
if (!tsconfig.exclude.includes('supabase')) throw new Error('tsconfig does not exclude supabase');
const nextConfig = await readFile(path.join(appDirectory, 'next.config.ts'), 'utf8');
for (const expected of ['poweredByHeader: false', 'typedRoutes: true', 'X-Content-Type-Options', 'X-Frame-Options']) {
  if (!nextConfig.includes(expected)) throw new Error(`next.config.ts missing ${expected}`);
}
for (const doctorRule of [
  'react-doctor/nextjs-no-redirect-in-try-catch',
  'react-doctor/nextjs-no-use-search-params-without-suspense',
  'react-doctor/auth-token-in-web-storage',
  'react-doctor/no-secrets-in-client-code',
  'react-doctor/raw-sql-injection-risk',
  'src/components/ui/**',
  'supabase/functions/**',
]) {
  if (!doctorConfig.includes(doctorRule)) throw new Error(`doctor.config.ts missing ${doctorRule}`);
}
if (!/^\d+\.\d+\.\d+$/.test(packageData.dependencies['server-only'] ?? '')) throw new Error('server-only is not exact semver');
for (const testDep of [
  '@testing-library/react',
  '@testing-library/dom',
  '@testing-library/jest-dom',
  '@testing-library/user-event',
  '@vitest/coverage-v8',
]) {
  if (!packageData.devDependencies[testDep]) throw new Error(`Missing test dependency ${testDep}`);
}
if (packageData.scripts['test:coverage'] !== 'vitest run --coverage') {
  throw new Error('missing test:coverage script');
}
await readFile(path.join(appDirectory, 'vitest.setup.ts'));
await readFile(path.join(appDirectory, 'vitest.server-only.ts'));
await readFile(path.join(appDirectory, '.env.example'));
const vitestConfig = await readFile(path.join(appDirectory, 'vitest.config.ts'), 'utf8');
if (!vitestConfig.includes("name: 'server'") || !vitestConfig.includes("name: 'client'")) {
  throw new Error('vitest.config.ts missing server/client projects');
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
if (!/^\d+\.\d+\.\d+$/.test(packageData.devDependencies.knip ?? '')) throw new Error('Knip is not exact semver');
if (packageData.scripts.knip !== 'knip') throw new Error('Knip command is missing');
if (oxfmtConfig.$schema !== './node_modules/oxfmt/configuration_schema.json') {
  throw new Error('Oxfmt config is missing schema reference');
}
if (oxfmtConfig.sortTailwindcss.stylesheet !== './app/globals.css') {
  throw new Error('Oxfmt does not use the Tailwind CSS v4 stylesheet');
}
if (JSON.stringify(oxfmtConfig.sortTailwindcss.functions) !== JSON.stringify(['cn', 'cva'])) {
  throw new Error('Oxfmt does not sort classes in project class helpers');
}
if (!oxfmtConfig.sortImports?.internalPattern?.includes('@/')) {
  throw new Error('Oxfmt does not configure sortImports for @/ aliases');
}
if (!/^\d+\.\d+\.\d+$/.test(packageData.dependencies.cnfast ?? '')) throw new Error('cnfast is not exact semver');
for (const dependency of ['cn', 'clsx', 'tailwind-merge']) {
  if (dependency in packageData.dependencies || dependency in packageData.devDependencies) {
    throw new Error(`${dependency} was not replaced by cnfast`);
  }
}
if (!/^\d+\.\d+\.\d+$/.test(packageData.devDependencies['react-grab'] ?? '')) {
  throw new Error('React Grab is not an exact dev dependency');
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
  'server-only',
])) {
  throw new Error('Knip does not match the managed ignoreDependencies list');
}
if (!gitignore.includes('node_modules')) throw new Error('generated .gitignore is missing');
for (const heading of ['## Design', '## Debugging', '## Review', '## Completion report']) {
  if (!agents.includes(heading)) throw new Error(`AGENTS.md lacks ${heading}`);
}
if (!agents.includes('docs/mknext.md')) throw new Error('AGENTS.md lacks docs/mknext.md pointer');
if (!context.includes('# Project context')) throw new Error('CONTEXT.md is missing');
const mknextGuide = await readFile(path.join(appDirectory, 'docs/mknext.md'), 'utf8');
if (!mknextGuide.includes('## 1. Set up a project')) {
  throw new Error('docs/mknext.md is missing');
}
const mknextSkill = await readFile(path.join(appDirectory, '.agents/skills/mknext/SKILL.md'), 'utf8');
if (!mknextSkill.includes('name: mknext') || !mknextSkill.includes('## 1. Set up a project')) {
  throw new Error('.agents/skills/mknext/SKILL.md is missing required frontmatter or self-contained body');
}
if (gitignore.includes('/docs/**')) throw new Error('generated app ignores project documentation');
if (page !== 'export default function Page() { return <main>Hello</main>; }\n') {
  throw new Error('generated app was not formatted');
}
NODE

# Use the repository's pinned linter with the generated package scripts.
ln -s "$root_dir/node_modules" "$test_dir/node_modules"
(
  cd "$test_dir/app"
  node --run lint -- oxlint.config.ts oxlint.audit.config.ts oxlint.complexity.config.ts scripts/lint-hook.mjs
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
assert.equal(base.rules['unicorn/prefer-array-find'], 'allow');
assert.equal(audit.rules['unicorn/prefer-array-find'], 'allow');
assert.equal(base.rules['typescript/prefer-find'], 'deny');
assert.equal(audit.rules['typescript/prefer-find'], 'deny');
assert.deepEqual(base.rules['typescript/array-type'], ['deny', { default: 'array-simple' }]);
assert.deepEqual(base.rules['no-warning-comments'], [
  'deny',
  { decoration: ['*'], location: 'anywhere', terms: ['todo', 'fixme', 'xxx', '@todo', '@nocommit'] },
]);
assert.equal(base.rules['default-case'], 'allow');
assert.deepEqual(base.rules['typescript/switch-exhaustiveness-check'], [
  'deny',
  {
    allowDefaultCaseForExhaustiveSwitch: true,
    considerDefaultExhaustiveForUnions: false,
    requireDefaultForNonUnion: true,
  },
]);
assert.equal(base.rules['capitalized-comments'], 'allow');
assert.equal(base.rules['import/no-namespace'], 'allow');
assert.equal(base.rules['unicorn/prefer-top-level-await'], 'allow');
assert.equal(base.rules['typescript/consistent-indexed-object-style'], 'allow');
assert.equal(base.rules['unicorn/no-immediate-mutation'], 'allow');
assert.equal(base.rules['promise/prefer-await-to-callbacks'], 'allow');
assert.ok(!base.rules['quality/no-array-filter-map'] || base.rules['quality/no-array-filter-map'] === 'allow');
assert.ok(!base.rules['quality/no-reduce-accumulator-copy'] || base.rules['quality/no-reduce-accumulator-copy'] === 'allow');
assert.equal(base.rules['typescript/prefer-reduce-type-parameter'], 'allow');
assert.equal(base.rules['react/no-direct-mutation-state'], 'deny');
assert.deepEqual(base.rules['react/jsx-no-target-blank'], ['deny', { forms: true }]);
assert.deepEqual(base.rules['react/jsx-curly-brace-presence'], ['warn', { props: 'never', children: 'ignore' }]);
assert.deepEqual(base.rules['unicorn/text-encoding-identifier-case'], ['deny', { withDash: true }]);
assert.equal(base.rules['no-unused-vars'][1].ignoreUsingDeclarations, true);
assert.equal(base.rules['no-unused-vars'][1].fix.imports, 'off');
assert.deepEqual(base.rules['landmines/no-comments'], ['deny', { allow: ['WARNING', 'SAFETY'] }]);
for (const rule of [
  'landmines/no-clipboard-read-text',
  'landmines/no-cold-import-in-test',
  'landmines/no-cold-start-in-test',
  'landmines/no-conditional-expect',
  'landmines/no-elapsed-time-bound',
  'landmines/no-explicit-return-types',
  'landmines/no-fixed-sleep',
  'landmines/no-flake-masking',
  'landmines/no-imported-mutation',
  'landmines/no-parameter-branch',
  'landmines/no-project-max-workers',
  'landmines/no-self-container-query',
  'landmines/no-shared-signal',
  'landmines/no-silent-catch',
  'landmines/no-stale-render-assertion',
  'landmines/no-styling-class-assertion',
  'landmines/no-test-doubles',
  'landmines/no-unsignaled-poll',
  'landmines/strict-msw',
]) {
  assert.equal(base.rules[rule], 'deny', `expected ${rule} to be deny`);
}
assert.equal(base.rules['sort-vars'], 'allow');
assert.equal(audit.rules['sort-vars'], 'allow');
assert.equal(base.rules['nextjs/no-async-client-component'], 'deny');
assert.equal(base.rules['no-script-url'], 'deny');
for (const a11yRule of [
  'jsx_a11y/aria-props',
  'jsx_a11y/aria-proptypes',
  'jsx_a11y/aria-unsupported-elements',
  'jsx_a11y/role-has-required-aria-props',
  'jsx_a11y/role-supports-aria-props',
]) {
  assert.equal(base.rules[a11yRule], 'deny', `expected ${a11yRule} to be deny`);
}
assert.equal(base.rules['no-restricted-imports'][0], 'deny');
for (const antiSlopRule of [
  'anti-slop/no-server-import-in-client',
  'anti-slop/no-service-role-in-client',
  'anti-slop/no-supabase-server-get-session',
  'anti-slop/require-supabase-error-check',
]) {
  assert.equal(base.rules[antiSlopRule], 'deny', `expected ${antiSlopRule} to be deny`);
}
assert.equal(audit.rules['landmines/no-inline-hex-encoding'], 'warn');
assert.equal(audit.rules['typescript/prefer-readonly-parameter-types'], 'allow');
assert.equal(audit.rules['sort-imports'], 'allow');
assert.equal(audit.rules['sort-keys'], 'allow');
assert.equal(audit.rules['react/forward-ref-uses-ref'], 'allow');
assert.equal(base.rules['unicorn/new-for-builtins'], 'deny');
assert.equal(base.rules['unicorn/no-this-assignment'], 'deny');
assert.equal(base.rules['nextjs/no-page-custom-font'], 'allow');
assert.equal(base.rules['nextjs/no-before-interactive-script-outside-document'], 'allow');
assert.equal(base.rules['node/global-require'], 'allow');
assert.equal(base.rules['node/callback-return'], 'allow');
assert.equal(base.rules['node/handle-callback-err'], 'allow');
assert.equal(base.rules['node/no-path-concat'], 'allow');
assert.equal(base.rules['react/no-set-state'], 'allow');
assert.equal(base.rules['unicorn/prefer-default-parameters'], 'allow');
assert.equal(base.rules['jsdoc/check-tag-names'], 'allow');
assert.equal(base.rules['jsdoc/require-property-type'], 'allow');
assert.equal(base.rules['import/no-amd'], 'allow');
assert.equal(base.rules['import/no-webpack-loader-syntax'], 'allow');
assert.equal(base.rules['typescript/no-require-imports'], 'deny');
assert.equal(base.rules['unicorn/prefer-module'], 'deny');
assert.equal(audit.rules['max-depth'], 'warn');
assert.equal(audit.rules['jsx_a11y/no-autofocus'], 'warn');
assert.equal(audit.rules['import/no-commonjs'], 'allow');
assert.deepEqual(audit.rules['unicorn/no-useless-undefined'], ['deny', { checkArguments: false }]);
for (const profile of [base, audit]) {
  assert.equal(profile.options.typeAware, true);
  assert.equal(profile.options.reportUnusedDisableDirectives, 'deny');
  assert.equal(profile.rules['react/react-in-jsx-scope'], 'allow');
  assert.equal(profile.rules['typescript/no-import-type-side-effects'], 'allow');
  assert.deepEqual(profile.rules['import/consistent-type-specifier-style'], ['deny', 'prefer-top-level']);
  const tsOverride = profile.overrides.find(
    override => override.files.includes('**/*.{ts,tsx,mts,cts}') && 'typescript/no-implied-eval' in override.rules,
  );
  assert.equal(profile.rules['no-implied-eval'], 'deny');
  assert.equal(profile.rules['prefer-promise-reject-errors'], 'deny');
  assert.equal(profile.rules['typescript/no-implied-eval'], 'allow');
  assert.equal(profile.rules['typescript/only-throw-error'], 'allow');
  assert.equal(profile.rules['typescript/prefer-promise-reject-errors'], 'allow');
  assert.equal(tsOverride?.rules['no-implied-eval'], 'allow');
  assert.equal(tsOverride?.rules['prefer-promise-reject-errors'], 'allow');
  assert.equal(tsOverride?.rules['typescript/no-implied-eval'], 'deny');
  assert.equal(tsOverride?.rules['typescript/prefer-promise-reject-errors'], 'deny');
  assert.equal(tsOverride?.rules['unicorn/new-for-builtins'], 'allow');
  assert.equal(tsOverride?.rules['unicorn/no-this-assignment'], 'allow');
  assert.deepEqual(
    Object.entries(profile.rules).filter(([name, value]) => name.startsWith('vitest/') && value !== 'allow'),
    [],
  );
}
assert.deepEqual(base.rules['jsx_a11y/alt-text'], ['deny', { img: ['Image'] }]);
assert.equal(base.rules['typescript/prefer-namespace-keyword'], 'allow');
assert.equal(base.rules['typescript/no-unsafe-class-instance-assignment'], 'deny');
assert.equal(base.rules['unicorn/no-instanceof-array'], 'deny');
assert.equal(base.rules['react/todo'], 'deny');
const baseTestOverrides = base.overrides.filter(
  override => override.files.some(file => file.includes('test,spec')),
);
assert.equal(baseTestOverrides.at(-2)?.rules['vitest/prefer-to-be-truthy'], 'allow');
assert.equal(baseTestOverrides.at(-2)?.rules['vitest/no-commented-out-tests'], 'allow');
assert.equal(baseTestOverrides.at(-2)?.rules['vitest/no-conditional-expect'], 'allow');
assert.equal(baseTestOverrides.at(-2)?.rules['vitest/prefer-todo'], 'allow');
assert.equal(baseTestOverrides.at(-2)?.rules['vitest/warn-todo'], 'deny');
assert.deepEqual(baseTestOverrides.at(-2)?.rules['no-empty-function'], [
  'warn',
  { allow: ['arrowFunctions', 'functions', 'methods'] },
]);
assert.equal(baseTestOverrides.at(-2)?.rules['vitest/consistent-test-it'], 'warn');
assert.equal(baseTestOverrides.at(-1)?.rules['anti-slop/no-ai-prose-tells'], 'allow');
const auditTestOverride = audit.overrides.find(
  override => JSON.stringify(override.files) === JSON.stringify(testScope(base)) && 'vitest/expect-expect' in override.rules,
);
assert.equal(auditTestOverride?.rules['vitest/expect-expect'], 'warn');
assert.deepEqual(auditTestOverride?.rules['vitest/valid-expect'], ['deny', { maxArgs: 2 }]);
assert.equal(auditTestOverride?.rules['vitest/warn-todo'], 'deny');
const auditPromotedVitest = audit.overrides.findLast(
  override => 'vitest/expect-expect' in override.rules,
);
assert.equal(auditPromotedVitest?.rules['vitest/expect-expect'], 'deny');
assert.deepEqual(auditPromotedVitest?.rules['vitest/valid-expect'], ['deny', { maxArgs: 2 }]);
assert.equal(auditPromotedVitest?.rules['vitest/warn-todo'], 'deny');
assert.equal(audit.rules['nextjs/no-page-custom-font'], 'allow');
assert.equal(audit.rules['react/todo'], 'deny');
NODE

cmp -s "$root_dir/templates/.gitignore" "$test_dir/app/.gitignore"
rg -q '^/test/$' "$root_dir/.gitignore"
rg -q '^/plans/$' "$test_dir/app/.gitignore"
rg -q '^/spec/$' "$test_dir/app/.gitignore"
[[ -f "$test_dir/app/CONTEXT.md" ]]

PATH="$root_dir/node_modules/.bin:$PATH" node "$root_dir/tests/generated_lint.mjs" "$test_dir/app"

(
  cd "$test_dir/app"
  node --input-type=module <<'NODE'
import { readFile, writeFile } from 'node:fs/promises';
const data = JSON.parse(await readFile('package.json', 'utf8'));
delete data.scripts.check;
data.scripts.fix = 'ultracite fix --unsafe';
data.scripts['lint:doctor'] = 'node custom-doctor.mjs';
await writeFile('package.json', `${JSON.stringify(data, null, 2)}\n`);
NODE
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet
  node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const data = JSON.parse(await readFile('package.json', 'utf8'));
assert.equal(data.scripts.check, 'ultracite check');
assert.equal(data.scripts.fix, 'ultracite fix --unsafe');
assert.equal(data.scripts['lint:doctor'], 'node custom-doctor.mjs');
NODE
)

printf 'PASS: generated app quality checks can run\n'
