import { lstat, readFile, readdir } from 'node:fs/promises';
import path from 'node:path';

export const classUtilityFiles = ['lib/utils.ts', 'src/lib/utils.ts', 'lib/utils.js', 'src/lib/utils.js'];
const classPackages = ['cn', 'clsx', 'tailwind-merge', 'cnfast'];
const classPackagePatterns = new Map(
  classPackages.map((name) => [name, new RegExp(`['"]${name}(?:/[^'"]*)?['"]`)]),
);
const sourceFilePattern = /\.(?:[cm]?[jt]sx?|vue|svelte|astro|mdx)$/;
const depGroups = ['dependencies', 'devDependencies', 'optionalDependencies'];
const excluded = new Set([
  'node_modules', '.git', '.next', '.turbo', '.vercel', 'dist', 'build', 'coverage',
  '.mknext-sync-backups', '.mknext-migrate-backups',
]);
const excludedFiles = new Set([
  'package.json',
  'oxlint.config.ts',
  'oxlint.audit.config.ts',
  'oxlint.complexity.config.ts',
]);
const SCAN_BATCH_SIZE = 32;

function isStandardHelper(source) {
  const compact = source.replace(/\s+/g, '').replace(/;/g, '').replace(/"/g, "'");
  if (compact === "export{cn}from'cn'") return true;
  for (const clsxImport of [
    "import{clsx,typeClassValue}from'clsx'",
    "import{typeClassValue,clsx}from'clsx'",
    "import{clsx}from'clsx'importtype{ClassValue}from'clsx'",
  ]) {
    const imports = `${clsxImport}import{twMerge}from'tailwind-merge'`;
    if (compact === `${imports}exportfunctioncn(...inputs:ClassValue[]){returntwMerge(clsx(inputs))}`) return true;
    if (compact === `${imports}exportconstcn=(...inputs:ClassValue[])=>twMerge(clsx(inputs))`) return true;
  }
  return compact === "import{clsx}from'clsx'import{twMerge}from'tailwind-merge'exportfunctioncn(...inputs){returntwMerge(clsx(inputs))}";
}

export async function planClassUtilities(directory, data) {
  const updates = new Map();
  const replacedPackages = new Set();
  const checkedSources = new Map();
  for (const file of classUtilityFiles) {
    let current = directory;
    let missing = false;
    for (const segment of file.split('/')) {
      current = path.join(current, segment);
      try {
        if ((await lstat(current)).isSymbolicLink()) throw new Error(`class utility refuses symbolic link: ${file}`);
      } catch (error) {
        if (error.code !== 'ENOENT') throw error;
        missing = true;
        break;
      }
    }
    if (missing) continue;
    const source = await readFile(current, 'utf8');
    if (isStandardHelper(source)) {
      const nextSource = "export { cn } from 'cnfast';\n";
      updates.set(file, nextSource);
      checkedSources.set(file, nextSource);
      for (const name of classPackages) {
        if (source.includes(`'${name}'`) || source.includes(`"${name}"`)) replacedPackages.add(name);
      }
    } else {
      checkedSources.set(file, source);
    }
  }

  const used = new Set();
  const neededForRemoval = new Set(
    [...replacedPackages].filter((name) =>
      depGroups.some((group) => Object.hasOwn(data[group] ?? {}, name)),
    ),
  );
  let needCnfastCheck = !(
    Object.hasOwn(data.dependencies ?? {}, 'cnfast') &&
    !Object.hasOwn(data.devDependencies ?? {}, 'cnfast') &&
    !Object.hasOwn(data.optionalDependencies ?? {}, 'cnfast')
  );

  function markMatches(source) {
    for (const name of neededForRemoval) {
      if (classPackagePatterns.get(name).test(source)) {
        used.add(name);
        neededForRemoval.delete(name);
      }
    }
    if (needCnfastCheck && classPackagePatterns.get('cnfast').test(source)) {
      used.add('cnfast');
      needCnfastCheck = false;
    }
  }

  for (const source of checkedSources.values()) {
    markMatches(source);
  }

  let hasSourceLinks = false;
  const shouldStop = () => (neededForRemoval.size === 0 || hasSourceLinks) && !needCnfastCheck;

  if (!shouldStop()) {
    const dirs = [''];
    const pendingFiles = [];

    const flushBatch = async () => {
      if (pendingFiles.length === 0) return;
      const batch = pendingFiles.splice(0, pendingFiles.length);
      const sources = await Promise.all(batch.map((file) => readFile(path.join(directory, file), 'utf8')));
      for (const source of sources) {
        markMatches(source);
        if (shouldStop()) return;
      }
    };

    while (dirs.length > 0 && !shouldStop()) {
      const relative = dirs.pop();
      const entries = await readdir(path.join(directory, relative), { withFileTypes: true });
      for (const entry of entries) {
        const file = relative ? `${relative}/${entry.name}` : entry.name;
        if (excluded.has(entry.name)) continue;
        if (entry.isSymbolicLink()) {
          hasSourceLinks = true;
          if (shouldStop()) break;
          continue;
        }
        if (entry.isDirectory()) {
          dirs.push(file);
        } else if (!checkedSources.has(file) && !excludedFiles.has(file) && sourceFilePattern.test(file)) {
          pendingFiles.push(file);
          if (pendingFiles.length >= SCAN_BATCH_SIZE) {
            await flushBatch();
            if (shouldStop()) break;
          }
        }
      }
    }
    if (!shouldStop()) {
      await flushBatch();
    }
  }

  for (const group of depGroups) {
    for (const name of replacedPackages) {
      if (!used.has(name) && !hasSourceLinks && Object.hasOwn(data[group] ?? {}, name)) {
        delete data[group][name];
      }
    }
  }
  let needsCnfast = false;
  if (used.has('cnfast')) {
    if (Object.hasOwn(data.devDependencies ?? {}, 'cnfast')) {
      delete data.devDependencies.cnfast;
    }
    if (Object.hasOwn(data.optionalDependencies ?? {}, 'cnfast')) {
      delete data.optionalDependencies.cnfast;
    }
    if (!Object.hasOwn(data.dependencies ?? {}, 'cnfast')) {
      needsCnfast = true;
    }
  }
  return { updates, needsCnfast };
}
