import assert from 'node:assert/strict';
import { execSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

process.chdir(process.argv[2]);
const { scripts } = JSON.parse(readFileSync('package.json', 'utf8'));
const { rules } = JSON.parse(execSync(`${scripts.lint} --print-config`));
assert.deepEqual(rules.complexity, ['deny', { max: 20 }]);
assert.deepEqual(rules['max-lines-per-function'], [
  'warn',
  { max: 300, skipBlankLines: true, skipComments: true, IIFEs: true },
]);
assert.equal(rules['no-shadow'], 'warn');

const pages = ['app/list/page.tsx', 'src/app/list/page.tsx'];
const moduleFile = 'lib/sample.ts';
const testFile = 'lib/sample.test.ts';
const script = 'scripts/sample.ts';
const files = [moduleFile, testFile, script, ...pages];

// Use identical code to isolate the effect of each file override.
const sample = `
export default function first(values: ReadonlyArray<number>) {
  return values.filter(x => x > 0)[0];
}
function setup() { return true; }
setup();
it('sample', () => {});
`;
writeFileSync('globals.d.ts', 'declare function it(title: string, body: () => void): void;');
for (const file of files) {
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, pages.includes(file) ? 'const Page = () => null; export default Page;' : sample);
}

function lint(name) {
  const output = execSync(`${scripts[name]} --format json ${files.join(' ')}`);
  return JSON.parse(output).diagnostics;
}

function warnings(report, rule) {
  return report
    .filter(({ code, severity }) => code === rule && severity === 'warning')
    .map(({ filename }) => filename)
    .sort();
}

const base = lint('lint');
const audit = lint('lint:audit');
const app = lint('lint:audit:app');
for (const report of [base, audit, app]) {
  assert.deepEqual(warnings(report, 'unicorn(prefer-array-find)'), []);
  assert.deepEqual(warnings(report, 'react(function-component-definition)'), pages);
  assert.deepEqual(warnings(report, 'vitest(consistent-test-it)'), report === app ? [] : [testFile]);
}
assert.deepEqual(warnings(base, 'eslint(id-length)'), [testFile, moduleFile]);
assert.deepEqual(warnings(base, 'typescript(prefer-find)'), []);
assert.deepEqual(warnings(audit, 'typescript(prefer-find)'), [testFile, moduleFile, script]);
assert.deepEqual(warnings(app, 'typescript(prefer-find)'), [moduleFile]);
assert.deepEqual(warnings(audit, 'import(no-default-export)'), [testFile, moduleFile, script]);
for (const rule of ['vitest(require-hook)', 'vitest(require-top-level-describe)']) {
  assert.deepEqual(warnings(base, rule), []);
  assert.deepEqual(warnings(audit, rule), [testFile]);
  assert.deepEqual(warnings(app, rule), []);
}
