import { auditScripts, lintPackages } from './oxlint.mjs';
import { cp, lstat, mkdir, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { planClassUtilities } from './class-utilities.mjs';
import { planAgentLintHooks } from './merge-agent-lint-hooks.mjs';
import { spawnSync } from 'node:child_process';

const [directory, rootDirectory, dryRun] = process.argv.slice(2);
const legacyConfig =
  /^(?:eslint\.config\.(?:[cm]?[jt]s)|\.eslintrc(?:\.(?:[cm]?js|json|ya?ml))?|prettier\.config\.(?:[cm]?[jt]s)|\.prettierrc(?:\.(?:[cm]?[jt]s|json5?|ya?ml|toml))?)$/;
const legacyDependency =
  /^(?:eslint(?:$|-)|typescript-eslint$|@(?:eslint|eslint-community|typescript-eslint|prettier)\/|@types\/eslint(?:$|-)|prettier(?:$|-)|@[^/]+\/(?:eslint(?:$|-)|prettier(?:$|-)))/;
const groups = ['dependencies', 'devDependencies', 'optionalDependencies'];
let packageManager = 'pnpm';

async function exists(file) {
  try {
    await lstat(path.join(directory, file));
    return true;
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    return false;
  }
}

async function assertLocal(file) {
  let current = directory;
  for (const segment of file.split('/')) {
    current = path.join(current, segment);
    try {
      if ((await lstat(current)).isSymbolicLink()) {
        throw new Error(`migration refuses symbolic link: ${file}`);
      }
    } catch (error) {
      if (error.code !== 'ENOENT') throw error;
    }
  }
}

function detectPnpmVersion() {
  const result = spawnSync('pnpm', ['--version'], { cwd: directory, encoding: 'utf8' });
  if (result.error || result.status !== 0) return null;
  const line = (result.stdout ?? '').trim().split(/\r?\n/).pop()?.trim() ?? '';
  return /^\d+\.\d+\.\d+/.test(line) ? line : null;
}

function run(...args) {
  let commandArgs = args;
  if (packageManager === 'npm') {
    if (args[0] === 'install') {
      commandArgs = ['install', '--include=dev'];
    } else if (args[0] === 'add') {
      const rest = args.slice(1);
      const isDev = rest.includes('--save-dev');
      const pkgs = rest.filter((arg) => !arg.startsWith('-'));
      commandArgs = ['install', '--include=dev', '--save-exact', ...(isDev ? ['--save-dev'] : []), ...pkgs];
    } else {
      commandArgs = ['exec', '--yes=false', '--', ...args.slice(1)];
    }
  }
  let env = process.env;
  if (packageManager === 'pnpm' && args[0] === 'add' && process.env.NODE_ENV === 'production') {
    env = { ...process.env };
    delete env.NODE_ENV;
  }
  const result = spawnSync(packageManager, commandArgs, { cwd: directory, env, stdio: 'inherit' });
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(`${packageManager} ${commandArgs.join(' ')} failed`);
}

function migrateCommand(command, staged = false) {
  return command
    .split(/(\s*(?:&&|\|\||;)\s*)/)
    .map((part) => {
      const match = part.match(
        /^(\s*)(?:(?:npx|pnpm exec|npm exec --|yarn exec)\s+)?(eslint|next lint|prettier)(?:\s|$)/,
      );
      if (!match) return part;
      const tool =
        match[2] === 'prettier'
          ? `oxfmt ${/(?:^|\s)(?:--check|-c)(?:\s|$)/.test(part) ? '--check' : '--write'}`
          : `oxlint${/(?:^|\s)--fix(?:\s|$)/.test(part) ? ' --fix' : ''}`;
      return `${match[1]}${tool}${staged ? '' : ' .'}`;
    })
    .join('');
}

async function migrate() {
  if (directory === rootDirectory || directory.startsWith(`${rootDirectory}${path.sep}`)) {
    throw new Error('cannot migrate the mknext installation');
  }
  await assertLocal('package.json');
  const original = JSON.parse(await readFile(path.join(directory, 'package.json'), 'utf8'));
  const names = await readdir(directory);
  if (original.packageManager) packageManager = original.packageManager.split('@')[0];
  else if (names.includes('pnpm-lock.yaml')) packageManager = 'pnpm';
  else if (names.some((name) => ['package-lock.json', 'npm-shrinkwrap.json'].includes(name)))
    packageManager = 'npm';
  else if (names.some((name) => ['yarn.lock', 'bun.lock', 'bun.lockb'].includes(name)))
    packageManager = 'unsupported';
  if (!['pnpm', 'npm'].includes(packageManager)) {
    throw new Error('migration supports npm and pnpm; keep other package managers unchanged');
  }
  const oldConfigs = names.filter((name) => legacyConfig.test(name));
  const hasOxlint = names.some((name) =>
    /^(?:\.oxlintrc\.jsonc?|oxlint\.config\.[cm]?[jt]s)$/.test(name),
  );
  const hasOxfmt = names.some((name) =>
    /^(?:\.oxfmtrc\.(?:jsonc?|[cm]?[jt]s)|oxfmt\.config\.[cm]?[jt]s)$/.test(name),
  );
  const hasPrettier =
    oldConfigs.some((name) => name.includes('prettier')) || original.prettier !== undefined;
  const hasComplexity =
    !hasOxlint ||
    (await exists('oxlint.config.ts')) ||
    (await exists('oxlint.complexity.config.ts'));

  const requiredDevPackages = [
    ...(hasOxlint ? ['@oxlint/plugins', 'oxlint'] : lintPackages),
    'oxfmt',
  ];
  const requiredDevSet = new Set(requiredDevPackages);

  const data = structuredClone(original);
  for (const group of groups) {
    for (const name of Object.keys(data[group] ?? {})) {
      if (
        legacyDependency.test(name) ||
        (group !== 'devDependencies' && requiredDevSet.has(name))
      ) {
        delete data[group][name];
      }
    }
  }
  if (packageManager === 'pnpm' && !data.packageManager) {
    const installedPnpm = detectPnpmVersion();
    if (installedPnpm) data.packageManager = `pnpm@${installedPnpm}`;
  }

  const missingDevPackages = requiredDevPackages.filter(
    (pkg) => !Object.hasOwn(data.devDependencies ?? {}, pkg),
  );

  data.scripts = Object.fromEntries(
    Object.entries(data.scripts ?? {}).map(([name, command]) => [name, migrateCommand(command)]),
  );
  const hasUltracite =
    !hasOxlint ||
    Object.hasOwn(data.devDependencies ?? {}, 'ultracite') ||
    Object.hasOwn(data.dependencies ?? {}, 'ultracite');
  Object.assign(data.scripts, {
    lint: hasOxlint ? data.scripts.lint || 'oxlint .' : 'oxlint --type-aware',
    ...(!hasOxlint ? auditScripts : {}),
    ...(hasUltracite
      ? {
          check: data.scripts.check || 'ultracite check',
          fix: data.scripts.fix || 'ultracite fix',
          'lint:doctor': data.scripts['lint:doctor'] || 'ultracite doctor',
        }
      : {}),
    format: 'oxfmt --check .',
    'format:write': 'oxfmt --write .',
  });
  if (hasComplexity) data.scripts['lint:complexity'] = 'oxlint -c oxlint.complexity.config.ts .';
  for (const [pattern, commands] of Object.entries(data['lint-staged'] ?? {})) {
    data['lint-staged'][pattern] = Array.isArray(commands)
      ? commands.map((command) => migrateCommand(command, true))
      : migrateCommand(commands, true);
  }
  const { updates: classUpdates, needsCnfast } = await planClassUtilities(directory, data);
  delete data.eslintConfig;
  delete data.prettier;

  const newFiles = [
    ...(!hasOxlint ? ['oxlint.config.ts', 'oxlint.audit.config.ts', 'tools/oxlint/anti-slop'] : []),
    ...(hasComplexity ? ['oxlint.complexity.config.ts'] : []),
    ...(!hasOxfmt ? ['.oxfmtrc.json'] : []),
    'scripts/lint-hook.mjs',
    '.pi/extensions/mknext-lint.js',
  ];
  for (const hookFile of [
    '.claude/settings.json',
    '.claude/settings.local.json',
    '.codex/hooks.json',
    '.agents/hooks.json',
  ]) {
    await assertLocal(hookFile);
  }
  const { updates: hookUpdates } = await planAgentLintHooks(directory, {
    packageManager,
    useUltracite: hasUltracite,
  });
  const hasMissingFile = (await Promise.all(newFiles.map((file) => exists(file)))).includes(false);
  if (
    hasOxlint &&
    hasOxfmt &&
    !hasMissingFile &&
    oldConfigs.length === 0 &&
    classUpdates.size === 0 &&
    hookUpdates.size === 0 &&
    missingDevPackages.length === 0 &&
    !needsCnfast &&
    JSON.stringify(data) === JSON.stringify(original)
  ) {
    console.log('Lint and format tools are already migrated.');
    return;
  }
  if (dryRun === '1') {
    console.log(
      'DRY RUN migrate: back up configs, replace ESLint/Prettier, migrate standard cn helpers, install packages with --save-exact',
    );
    return;
  }
  const otherLocks = [
    'package-lock.json',
    'npm-shrinkwrap.json',
    'yarn.lock',
    'bun.lock',
    'bun.lockb',
  ];
  const hookBackupTargets = [];
  const managedNestedFiles = ['scripts/lint-hook.mjs', '.pi/extensions/mknext-lint.js'];
  for (const rel of [...managedNestedFiles, ...hookUpdates.keys()]) {
    const parts = rel.split('/');
    let backupTarget = rel;
    let prefix = '';
    for (let index = 0; index < parts.length - 1; index += 1) {
      prefix = prefix ? `${prefix}/${parts[index]}` : parts[index];
      if (!(await exists(prefix))) {
        backupTarget = prefix;
        break;
      }
    }
    hookBackupTargets.push(backupTarget);
  }
  const files = [
    ...new Set([
      'package.json',
      ...classUpdates.keys(),
      'pnpm-lock.yaml',
      '.gitignore',
      ...otherLocks,
      ...oldConfigs,
      ...newFiles.filter((file) => !managedNestedFiles.includes(file)),
      ...hookBackupTargets,
    ]),
  ];
  for (const file of [...files, '.mknext-migrate-backups']) await assertLocal(file);
  const backupRoot = path.join(directory, '.mknext-migrate-backups');
  await mkdir(backupRoot, { recursive: true });
  const backup = await mkdtemp(path.join(backupRoot, 'migration-'));
  const previous = new Map();
  for (const file of files) {
    previous.set(file, await exists(file));
    if (previous.get(file)) {
      await mkdir(path.dirname(path.join(backup, file)), { recursive: true });
      await cp(path.join(directory, file), path.join(backup, file), { recursive: true });
    }
  }
  try {
    const gitignore = (await exists('.gitignore'))
      ? await readFile(path.join(directory, '.gitignore'), 'utf8')
      : '';
    const ignored = ['/.mknext-migrate-backups/', '/node_modules/'].filter(
      (pattern) => !gitignore.split('\n').includes(pattern),
    );
    if (ignored.length > 0) {
      await writeFile(
        path.join(directory, '.gitignore'),
        `${gitignore}${gitignore.endsWith('\n') || !gitignore ? '' : '\n'}${ignored.join('\n')}\n`,
      );
    }
    let installedOxfmtEarly = false;
    if (!hasOxfmt) {
      if (hasPrettier) {
        // Install only oxfmt before removing legacy dependencies so npm does not
        // evaluate ultracite's optional eslint peer range against eslint <10.
        if (data.packageManager && !original.packageManager) {
          const prePkg = { ...original, packageManager: data.packageManager };
          await writeFile(path.join(directory, 'package.json'), `${JSON.stringify(prePkg, null, 2)}\n`);
        }
        if (missingDevPackages.includes('oxfmt')) {
          run('add', '--save-dev', '--save-exact', 'oxfmt');
          installedOxfmtEarly = true;
          const afterOxfmt = JSON.parse(await readFile(path.join(directory, 'package.json'), 'utf8'));
          if (afterOxfmt.devDependencies?.oxfmt) {
            data.devDependencies = {
              ...(data.devDependencies ?? {}),
              oxfmt: afterOxfmt.devDependencies.oxfmt,
            };
          }
        }
        run('exec', 'oxfmt', '--migrate=prettier');
        if (!(await exists('.oxfmtrc.json')))
          throw new Error('Oxfmt did not create its configuration');
      } else {
        const formatter = JSON.parse(
          await readFile(path.join(rootDirectory, 'templates/.oxfmtrc.json'), 'utf8'),
        );
        if (await exists('src/app/globals.css'))
          formatter.sortTailwindcss.stylesheet = './src/app/globals.css';
        else if (!(await exists('app/globals.css'))) delete formatter.sortTailwindcss;
        await writeFile(
          path.join(directory, '.oxfmtrc.json'),
          `${JSON.stringify(formatter, null, 2)}\n`,
        );
      }
    }
    for (const file of newFiles) {
      if (file === '.oxfmtrc.json' || (await exists(file))) continue;
      await mkdir(path.dirname(path.join(directory, file)), { recursive: true });
      await cp(path.join(rootDirectory, 'templates', file), path.join(directory, file), {
        recursive: true,
      });
    }
    for (const [file, source] of hookUpdates) {
      await mkdir(path.dirname(path.join(directory, file)), { recursive: true });
      await writeFile(path.join(directory, file), source);
    }
    for (const [file, source] of classUpdates) {
      await writeFile(path.join(directory, file), source);
    }
    for (const file of oldConfigs) await rm(path.join(directory, file), { force: true });
    await writeFile(path.join(directory, 'package.json'), `${JSON.stringify(data, null, 2)}\n`);

    const remainingDev = missingDevPackages.filter(
      (pkg) => !(installedOxfmtEarly && pkg === 'oxfmt'),
    );
    if (needsCnfast) {
      run('add', '--save-exact', 'cnfast');
    }
    if (remainingDev.length > 0) {
      run('add', '--save-dev', '--save-exact', ...remainingDev);
    }
    if (!needsCnfast && remainingDev.length === 0) {
      run('install', '--no-frozen-lockfile', '--no-prod');
    }

    const createdConfigs = newFiles.filter(
      (file) => !managedNestedFiles.includes(file) && !previous.get(file),
    );
    const createdNested = managedNestedFiles.filter((file) => {
      const parts = file.split('/');
      let prefix = '';
      for (const part of parts) {
        prefix = prefix ? `${prefix}/${part}` : part;
        if (previous.get(prefix) === false) return true;
      }
      return false;
    });
    run(
      'exec',
      'oxfmt',
      '--write',
      'package.json',
      ...classUpdates.keys(),
      ...createdConfigs,
      ...createdNested,
      ...hookUpdates.keys(),
    );
    if (classUpdates.size > 0) console.log('Migrated standard class helpers to cnfast.');
    console.log(`Migrated ESLint and Prettier to Oxlint and Oxfmt. Backup: ${backup}`);
    console.log('Review custom ESLint rules in the backup before removing it.');
  } catch (error) {
    for (const [file, existed] of previous) {
      await assertLocal(file);
      await rm(path.join(directory, file), { recursive: true, force: true });
      if (existed) {
        await mkdir(path.dirname(path.join(directory, file)), { recursive: true });
        await cp(path.join(backup, file), path.join(directory, file), { recursive: true });
      }
    }
    throw new Error(
      `${error.message}; restored project files from ${backup}. Reinstall original dependencies if needed.`,
    );
  }
}

try {
  await migrate();
} catch (error) {
  console.error(`mknext: ${error.message}`);
  process.exitCode = 1;
}
