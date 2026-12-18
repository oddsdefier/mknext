import { auditScripts, lintDependencies } from './oxlint.mjs';
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { planClassUtilities } from './class-utilities.mjs';

const appDirectory = process.argv[2];
const sync = process.argv[3] === '--sync';
const packageManagerOnly = process.argv[3] === '--package-manager-only';
const packageFile = path.join(appDirectory, 'package.json');
const packageData = JSON.parse(await readFile(packageFile, 'utf8'));

packageData.private = true;
if (!sync) packageData.type = 'module';
packageData.packageManager = `pnpm@${process.env.PNPM_VERSION}`;
packageData.engines = {
  ...(packageData.engines ?? {}),
  node: `^${process.env.NODE_MIN_VERSION} || >=24.15.0`,
};
for (const dependency of sync ? [] : [
  'clsx',
  'eslint',
  'eslint-config-next',
  'prettier',
  'prettier-plugin-tailwindcss',
  'tailwind-merge',
]) {
  delete packageData.dependencies?.[dependency];
  delete packageData.devDependencies?.[dependency];
}
if (!packageManagerOnly) {
  packageData.scripts = {
    ...packageData.scripts,
    dev: 'next dev',
    build: 'next build',
    start: 'next start',
    lint: 'oxlint --type-aware',
    ...auditScripts,
    'lint:complexity': 'oxlint -c oxlint.complexity.config.ts .',
    'lint:doctor': 'ultracite doctor',
    check: 'ultracite check',
    fix: 'ultracite fix',
    format: 'oxfmt --check .',
    'format:write': 'oxfmt --write .',
    typecheck: 'next typegen && tsc --noEmit',
    test: 'vitest',
    'test:run': 'vitest run',
    'test:coverage': 'vitest run --coverage',
    doctor: 'react-doctor --no-score --blocking error',
    knip: 'knip',
    audit: 'pnpm audit',
    secrets: 'gitleaks git --redact .',
    ci: 'mknext ci',
    prepare: 'husky',
    ...(sync ? packageData.scripts : {}),
    ...(sync && packageData.scripts?.lint === 'oxlint .' ? { lint: 'oxlint --type-aware' } : {}),
  };
  packageData.dependencies = {
    ...(packageData.dependencies ?? {}),
    'class-variance-authority': process.env.CVA_VERSION,
    ...(!sync ? { cnfast: process.env.CNFAST_VERSION } : {}),
    next: process.env.NEXT_VERSION,
    react: process.env.REACT_VERSION,
    'react-dom': process.env.REACT_DOM_VERSION,
    'server-only': process.env.SERVER_ONLY_VERSION,
  };
  packageData.devDependencies = {
    ...(packageData.devDependencies ?? {}),
    '@changesets/cli': process.env.CHANGESETS_VERSION,
    ...lintDependencies,
    '@tailwindcss/postcss': process.env.TAILWIND_POSTCSS_VERSION,
    '@testing-library/dom': process.env.TESTING_LIBRARY_DOM_VERSION,
    '@testing-library/jest-dom': process.env.TESTING_LIBRARY_JEST_DOM_VERSION,
    '@testing-library/react': process.env.TESTING_LIBRARY_REACT_VERSION,
    '@testing-library/user-event': process.env.TESTING_LIBRARY_USER_EVENT_VERSION,
    '@types/node': process.env.TYPES_NODE_VERSION,
    '@types/react': process.env.TYPES_REACT_VERSION,
    '@types/react-dom': process.env.TYPES_REACT_DOM_VERSION,
    '@vitejs/plugin-react': process.env.VITE_REACT_VERSION,
    '@vitest/coverage-v8': process.env.VITEST_COVERAGE_V8_VERSION,
    'babel-plugin-react-compiler': process.env.REACT_COMPILER_VERSION,
    husky: process.env.HUSKY_VERSION,
    jsdom: process.env.JSDOM_VERSION,
    knip: process.env.KNIP_VERSION,
    'lint-staged': process.env.LINT_STAGED_VERSION,
    oxfmt: process.env.OXFMT_VERSION,
    'react-doctor': process.env.REACT_DOCTOR_VERSION,
    'react-grab': process.env.REACT_GRAB_VERSION,
    tailwindcss: process.env.TAILWIND_VERSION,
    typescript: process.env.TYPESCRIPT_VERSION,
    vitest: process.env.VITEST_VERSION,
  };
  const preservedStaged =
    sync && packageData['lint-staged'] && typeof packageData['lint-staged'] === 'object' && !Array.isArray(packageData['lint-staged'])
      ? { ...packageData['lint-staged'] }
      : {};
  if (preservedStaged['*.{js,jsx,ts,tsx,json,css,md}'] === 'oxfmt --write') {
    delete preservedStaged['*.{js,jsx,ts,tsx,json,css,md}'];
  }
  packageData['lint-staged'] = {
    '*.{js,jsx,ts,tsx,mjs,cjs,mts,cts}': ['oxlint --fix', 'oxfmt --write'],
    '*.{json,css,md}': 'oxfmt --write',
    ...preservedStaged,
  };
  if (!sync) {
    for (const dependencyGroup of [packageData.dependencies, packageData.devDependencies]) {
      for (const dependency of Object.keys(dependencyGroup ?? {})) {
        dependencyGroup[dependency] = dependencyGroup[dependency].replace(/^[~^]/, '');
      }
    }
  }
}

if (sync) {
  const updates = await planClassUtilities(appDirectory, packageData);
  for (const [file, source] of updates) await writeFile(path.join(appDirectory, file), source);
}

await writeFile(packageFile, `${JSON.stringify(packageData, null, 2)}\n`);
