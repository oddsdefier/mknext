import {
  auditScripts,
  createDevPackages,
  createProdPackages,
  legacyReplacedPackages,
  lintPackages,
} from './oxlint.mjs';
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { planClassUtilities } from './class-utilities.mjs';

const appDirectory = process.argv[2];
const extraArgs = process.argv.slice(3);
const sync = extraArgs.includes('--sync');
const packageManagerOnly = extraArgs.includes('--package-manager-only');
const knipTemplateIndex = extraArgs.indexOf('--knip-template');
const knipTemplatePath =
  knipTemplateIndex !== -1 ? extraArgs[knipTemplateIndex + 1] : undefined;
const installPlanIndex = extraArgs.indexOf('--install-plan');
const installPlanPath =
  installPlanIndex !== -1 ? extraArgs[installPlanIndex + 1] : undefined;

const packageFile = path.join(appDirectory, 'package.json');
const packageData = JSON.parse(await readFile(packageFile, 'utf8'));
const nodeMinVersion = process.env.NODE_MIN_VERSION || '22.22.2';

if (!sync && process.env.MKNEXT_APP_NAME) {
  packageData.name = process.env.MKNEXT_APP_NAME;
}
packageData.private = true;
if (!sync) packageData.type = 'module';
if (process.env.PNPM_VERSION && (!sync || !packageData.packageManager)) {
  packageData.packageManager = `pnpm@${process.env.PNPM_VERSION}`;
}
packageData.engines = {
  ...(packageData.engines ?? {}),
  node: `^${nodeMinVersion} || >=24.15.0`,
};

const createCleanupPackages = sync
  ? []
  : [
      ...legacyReplacedPackages,
      ...(packageManagerOnly ? [] : [...createProdPackages, ...createDevPackages]),
    ];

for (const dependency of createCleanupPackages) {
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

  const preservedStaged =
    sync &&
    packageData['lint-staged'] &&
    typeof packageData['lint-staged'] === 'object' &&
    !Array.isArray(packageData['lint-staged'])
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
        if (typeof dependencyGroup[dependency] === 'string') {
          dependencyGroup[dependency] = dependencyGroup[dependency].replace(/^[~^]/, '');
        }
      }
    }
    if (installPlanPath) {
      await writeFile(
        installPlanPath,
        `prod=${createProdPackages.join(' ')}\ndev=${createDevPackages.join(' ')}\n`,
      );
    }
  }
}

if (sync) {
  const { updates, needsCnfast } = await planClassUtilities(appDirectory, packageData);
  await Promise.all(
    [...updates].map(([file, source]) => writeFile(path.join(appDirectory, file), source)),
  );
  if (knipTemplatePath) {
    const knipPath = path.join(appDirectory, 'knip.json');
    const [templateRaw, currentRaw] = await Promise.all([
      readFile(knipTemplatePath, 'utf8'),
      readFile(knipPath, 'utf8'),
    ]);
    const template = JSON.parse(templateRaw);
    const current = JSON.parse(currentRaw);
    const unionStrings = (existing, managed) => {
      const list = Array.isArray(existing) ? [...existing] : [];
      for (const item of Array.isArray(managed) ? managed : []) {
        if (!list.includes(item)) list.push(item);
      }
      return list;
    };
    const merged = { ...template, ...current };
    if (template.ignore) merged.ignore = unionStrings(current.ignore, template.ignore);
    if (template.ignoreDependencies) {
      merged.ignoreDependencies = unionStrings(
        current.ignoreDependencies,
        template.ignoreDependencies,
      );
    }
    if (template.ignoreBinaries) {
      merged.ignoreBinaries = unionStrings(current.ignoreBinaries, template.ignoreBinaries);
    }
    if (template.ignoreIssues && typeof template.ignoreIssues === 'object') {
      const nextIssues = { ...(current.ignoreIssues ?? {}) };
      for (const [pattern, issues] of Object.entries(template.ignoreIssues)) {
        nextIssues[pattern] = unionStrings(nextIssues[pattern], issues);
      }
      merged.ignoreIssues = nextIssues;
    }
    const rawKnip = packageData.devDependencies?.knip ?? packageData.dependencies?.knip ?? '';
    const knipVersion = typeof rawKnip === 'string' ? rawKnip.replace(/^[~^]/, '') : '';
    if (
      /^\d+\.\d+\.\d+$/.test(knipVersion) &&
      typeof merged.$schema === 'string' &&
      merged.$schema.startsWith('https://unpkg.com/knip@')
    ) {
      merged.$schema = `https://unpkg.com/knip@${knipVersion}/schema.json`;
    }
    await writeFile(knipPath, `${JSON.stringify(merged, null, 2)}\n`);
  }
  if (installPlanPath) {
    const hasDep = (name) =>
      Object.hasOwn(packageData.dependencies ?? {}, name) ||
      Object.hasOwn(packageData.devDependencies ?? {}, name);
    const missingProd = needsCnfast ? ['cnfast'] : [];
    const missingDev = [...lintPackages, 'oxfmt'].filter((pkg) => !hasDep(pkg));
    await writeFile(
      installPlanPath,
      `prod=${missingProd.join(' ')}\ndev=${missingDev.join(' ')}\n`,
    );
  }
}

await writeFile(packageFile, `${JSON.stringify(packageData, null, 2)}\n`);
