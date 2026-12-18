import { readFile } from 'node:fs/promises';
import path from 'node:path';

const REGISTRY = (process.env.npm_config_registry || 'https://registry.npmjs.org').replace(
  /\/+$/,
  '',
);
const MIN_AGE_MS = 4320 * 60_000;
const EXACT_RE = /^\d+\.\d+\.\d+$/;

const TRACKED = {
  CLOUDFLARE_OXLINT_CONFIG_VERSION: '@cloudflare/oxlint-config',
  CNFAST_VERSION: 'cnfast',
  CVA_VERSION: 'class-variance-authority',
  LANDMINES_VERSION: '@interfere/landmines',
  NEXT_VERSION: 'next',
  OXFMT_VERSION: 'oxfmt',
  OXlint_VERSION: 'oxlint',
  OXlint_TSGOLINT_VERSION: 'oxlint-tsgolint',
  REACT_DOCTOR_VERSION: 'react-doctor',
  REACT_GRAB_VERSION: 'react-grab',
  REACT_VERSION: 'react',
  SHADCN_VERSION: 'shadcn',
  SUPABASE_CLI_VERSION: 'supabase',
  SUPABASE_JS_VERSION: '@supabase/supabase-js',
  SUPABASE_SSR_VERSION: '@supabase/ssr',
  TAILWIND_VERSION: 'tailwindcss',
  TYPESCRIPT_VERSION: 'typescript',
  ULTRACITE_VERSION: 'ultracite',
  VITEST_VERSION: 'vitest',
  ZOD_VERSION: 'zod',
};

function parseVersionsEnv(content) {
  const vars = {};
  for (const line of content.split('\n')) {
    const match = /^([A-Za-z_][A-Za-z0-9_]*)=(.+)$/.exec(line.trim());
    if (match) vars[match[1]] = match[2].trim();
  }
  return vars;
}

function parseExcludes(content) {
  const excludes = [];
  let inList = false;
  for (const raw of content.split('\n')) {
    const line = raw.replace(/#.*$/, '').trimEnd();
    if (!line.trim()) continue;
    if (inList) {
      const item = /^\s*-\s+['"]?([^'"]+)['"]?$/.exec(line);
      if (item) {
        excludes.push(item[1].trim());
        continue;
      }
      inList = false;
    }
    if (/^minimumReleaseAgeExclude:\s*$/.test(line)) inList = true;
  }
  return excludes;
}

function parseSemver(v) {
  return EXACT_RE.test(v) ? v.split('.').map(Number) : null;
}

function cmp(a, b) {
  return a[0] !== b[0] ? a[0] - b[0] : a[1] !== b[1] ? a[1] - b[1] : a[2] - b[2];
}

async function fetchPackument(pkg) {
  const res = await fetch(`${REGISTRY}/${encodeURIComponent(pkg)}`, {
    headers: { accept: 'application/json' },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

const rootDir = path.resolve(import.meta.dirname, '..');
const env = parseVersionsEnv(await readFile(path.join(rootDir, 'versions.env'), 'utf8'));
const workspace = await readFile(path.join(rootDir, 'templates/pnpm-workspace.yaml'), 'utf8');
const nowMs = Date.now();

const updates = [];
for (const [varName, pkg] of Object.entries(TRACKED)) {
  const floor = env[varName];
  if (!floor || !EXACT_RE.test(floor)) continue;
  try {
    const data = await fetchPackument(pkg);
    const latest = data['dist-tags']?.latest;
    const latestParts = parseSemver(latest);
    const floorParts = parseSemver(floor);
    if (!latestParts || !floorParts || cmp(latestParts, floorParts) <= 0) continue;
    const publishedMs = Date.parse(data.time?.[latest] ?? '');
    if (!Number.isFinite(publishedMs) || nowMs - publishedMs < MIN_AGE_MS) continue;
    updates.push(`- ${pkg} (${varName}): floor ${floor} -> mature latest ${latest}`);
  } catch (error) {
    updates.push(`- ${pkg} (${varName}): check failed (${error.message})`);
  }
}

const maturedExcludes = [];
for (const entry of parseExcludes(workspace)) {
  const at = entry.lastIndexOf('@');
  if (at <= 0) continue;
  const pkg = entry.slice(0, at);
  const ver = entry.slice(at + 1);
  try {
    const data = await fetchPackument(pkg);
    const publishedMs = Date.parse(data.time?.[ver] ?? '');
    if (Number.isFinite(publishedMs) && nowMs - publishedMs >= MIN_AGE_MS) {
      maturedExcludes.push(`- ${entry} (published ${data.time[ver]}, >72h old — safe to remove)`);
    }
  } catch {
    // Skip transient lookup errors for exclude entries.
  }
}

const lines = ['# Weekly version and workspace audit', ''];
lines.push('## Mature updates above current floors');
lines.push(...(updates.length > 0 ? updates : ['- None']));
lines.push('', '## Matured minimumReleaseAgeExclude entries');
lines.push(...(maturedExcludes.length > 0 ? maturedExcludes : ['- None']), '');

const report = `${lines.join('\n')}\n`;
process.stdout.write(report);
if (process.env.GITHUB_STEP_SUMMARY) {
  const { appendFile } = await import('node:fs/promises');
  await appendFile(process.env.GITHUB_STEP_SUMMARY, report);
}
