import { existsSync } from 'node:fs';
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';

const [appDirectory, rootDirectory] = process.argv.slice(2);
if (!appDirectory || !rootDirectory) {
  console.error('Usage: node add-supabase.mjs <app-dir> <mknext-root>');
  process.exit(1);
}

const packageFile = path.join(appDirectory, 'package.json');
const packageData = JSON.parse(await readFile(packageFile, 'utf8'));

const supabaseScripts = {
  'db:types': 'supabase gen types typescript --local > types/supabase.ts',
  'db:lint': 'supabase db lint --schema public --fail-on warning',
  'db:advisors': 'supabase db advisors --type security --fail-on error',
  'db:test': 'supabase test db',
};

packageData.scripts = {
  ...supabaseScripts,
  ...(packageData.scripts ?? {}),
};

packageData.dependencies = {
  ...(packageData.dependencies ?? {}),
  '@supabase/ssr': process.env.SUPABASE_SSR_VERSION,
  '@supabase/supabase-js': process.env.SUPABASE_JS_VERSION,
  'server-only': process.env.SERVER_ONLY_VERSION,
  zod: process.env.ZOD_VERSION,
};

packageData.devDependencies = {
  ...(packageData.devDependencies ?? {}),
  supabase: process.env.SUPABASE_CLI_VERSION,
};

await writeFile(packageFile, `${JSON.stringify(packageData, null, 2)}\n`);

const knipFile = path.join(appDirectory, 'knip.json');
if (existsSync(knipFile)) {
  const knip = JSON.parse(await readFile(knipFile, 'utf8'));
  const unionStrings = (existing, additions) => {
    const list = Array.isArray(existing) ? [...existing] : [];
    for (const item of additions) {
      if (!list.includes(item)) list.push(item);
    }
    return list;
  };
  knip.entry = unionStrings(knip.entry, [
    'lib/supabase/client.ts',
    'lib/supabase/server.ts',
    'lib/supabase/admin.ts',
  ]);
  if (Array.isArray(knip.ignoreDependencies)) {
    knip.ignoreDependencies = knip.ignoreDependencies.filter((dep) => dep !== 'server-only');
  }
  knip.ignoreIssues = { ...(knip.ignoreIssues ?? {}) };
  const managedIssues = {
    'lib/supabase/client.ts': ['exports'],
    'lib/supabase/server.ts': ['exports'],
    'lib/supabase/admin.ts': ['exports'],
    'types/supabase.ts': ['files', 'exports', 'types'],
    'src/types/supabase.ts': ['files', 'exports', 'types'],
  };
  for (const [pattern, issues] of Object.entries(managedIssues)) {
    knip.ignoreIssues[pattern] = unionStrings(knip.ignoreIssues[pattern], issues);
  }
  await writeFile(knipFile, `${JSON.stringify(knip, null, 2)}\n`);
}

const envExampleFile = path.join(appDirectory, '.env.example');
const supabaseEnvTemplate = await readFile(
  path.join(rootDirectory, 'templates/addons/supabase/.env.example'),
  'utf8',
);
if (!existsSync(envExampleFile)) {
  await writeFile(envExampleFile, supabaseEnvTemplate);
} else {
  const currentEnv = await readFile(envExampleFile, 'utf8');
  if (!currentEnv.includes('NEXT_PUBLIC_SUPABASE_URL=')) {
    const separator = currentEnv.trim().length > 0 ? '\n' : '';
    const trimmed = currentEnv.endsWith('\n') || currentEnv.length === 0 ? currentEnv : `${currentEnv}\n`;
    await writeFile(envExampleFile, `${trimmed}${separator}${supabaseEnvTemplate}`);
  }
}
