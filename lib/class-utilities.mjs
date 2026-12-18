import { lstat, readFile, readdir } from 'node:fs/promises';
import path from 'node:path';

export const classUtilityFiles = ['lib/utils.ts', 'src/lib/utils.ts', 'lib/utils.js', 'src/lib/utils.js'];
const classPackages = ['cn', 'clsx', 'tailwind-merge', 'cnfast'];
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

export async function planClassUtilities(directory, data, env = process.env) {
  const updates = new Map();
  const replacedPackages = new Set();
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
    if (!isStandardHelper(source)) continue;
    updates.set(file, "export { cn } from 'cnfast';\n");
    for (const name of classPackages) {
      if (source.includes(`'${name}'`) || source.includes(`"${name}"`)) replacedPackages.add(name);
    }
  }

  const used = new Set();
  let hasSourceLinks = false;
  async function scan(relative = '') {
    for (const entry of await readdir(path.join(directory, relative), { withFileTypes: true })) {
      const file = path.join(relative, entry.name);
      if (excluded.has(entry.name)) continue;
      if (entry.isSymbolicLink()) {
        hasSourceLinks = true;
        continue;
      }
      if (entry.isDirectory()) {
        await scan(file);
      } else if (!excludedFiles.has(file) && /\.(?:[cm]?[jt]sx?|vue|svelte|astro|mdx)$/.test(file)) {
        const source = updates.get(file) ?? await readFile(path.join(directory, file), 'utf8');
        for (const name of classPackages) {
          if (new RegExp(`['"]${name}(?:/[^'"]*)?['"]`).test(source)) used.add(name);
        }
      }
    }
  }
  await scan();
  for (const group of ['dependencies', 'devDependencies', 'optionalDependencies']) {
    for (const name of replacedPackages) {
      if (!used.has(name) && !hasSourceLinks) delete data[group]?.[name];
    }
  }
  if (used.has('cnfast')) {
    data.dependencies = { ...data.dependencies, cnfast: env.CNFAST_VERSION };
    delete data.devDependencies?.cnfast;
    delete data.optionalDependencies?.cnfast;
  }
  return updates;
}
