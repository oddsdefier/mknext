/* oxlint-disable anti-slop/no-runtime-typeof -- Zero-dep JSON stdin boundary parser. */
import { spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { existsSync, readFileSync, realpathSync } from 'node:fs';
import path from 'node:path';

const STDIN_TIMEOUT_MS = 1000;
const LINT_EXT_RE = /\.(?:[cm]?[jt]sx?)$/iu;
const FORMAT_EXT_RE = /\.(?:[cm]?[jt]sx?|jsonc?|css|md|mdx|ya?ml|html)$/iu;
const PATCH_FILE_RE = /^\*\*\* (?:Add File|Update File|Move to): (?<file>.+)$/gmu;
const IGNORED_DIRS = new Set([
  '.git',
  '.mknext-migrate-backups',
  '.mknext-sync-backups',
  '.next',
  '.react-doctor',
  '.vercel',
  'build',
  'coverage',
  'node_modules',
  'out',
]);
const PATH_KEYS = ['file_path', 'filePath', 'path', 'Path', 'TargetFile'];

function parseJson(raw) {
  try {
    return JSON.parse(raw);
  } catch {
    return null;
  }
}

async function readStdin() {
  if (process.stdin.isTTY) {
    return '';
  }
  let raw = '';
  const controller = new AbortController();
  const timer = setTimeout(() => {
    controller.abort();
  }, STDIN_TIMEOUT_MS);
  const onData = (chunk) => {
    raw += String(chunk);
    if (parseJson(raw) !== null) {
      controller.abort();
    }
  };
  process.stdin.on('data', onData);
  try {
    await once(process.stdin, 'end', { signal: controller.signal });
  } catch {
    return raw;
  } finally {
    clearTimeout(timer);
    process.stdin.off('data', onData);
    process.stdin.pause();
  }
  return raw;
}

function collectStrings(value, out) {
  if (typeof value === 'string') {
    out.push(value);
    return;
  }
  if (Array.isArray(value)) {
    for (const item of value) {
      collectStrings(item, out);
    }
    return;
  }
  if (value !== null && typeof value === 'object') {
    for (const item of Object.values(value)) {
      collectStrings(item, out);
    }
  }
}

function extractPatchFiles(source) {
  const strings = [];
  collectStrings(source, strings);
  const files = [];
  for (const text of strings) {
    for (const match of text.matchAll(PATCH_FILE_RE)) {
      const candidate = match.groups?.file?.trim();
      if (candidate) {
        files.push(candidate);
      }
    }
  }
  return files;
}

function extractObjectPaths(source) {
  if (source === null || typeof source !== 'object') {
    return [];
  }
  const files = [];
  for (const key of PATH_KEYS) {
    const value = source[key];
    if (typeof value === 'string' && value.length > 0) {
      files.push(value);
    }
  }
  if (Array.isArray(source.replacements)) {
    for (const item of source.replacements) {
      files.push(...extractObjectPaths(item));
    }
  }
  return files;
}

function extractCandidates(payload, isAntigravity) {
  if (isAntigravity) {
    return extractObjectPaths(payload.toolCall?.args);
  }
  const toolName = payload.tool_name ?? payload.toolName;
  let source = payload.tool_input ?? payload.input ?? payload.toolArgs ?? payload;
  if (typeof source === 'string') {
    source = parseJson(source) ?? source;
  }
  if (toolName === 'apply_patch') {
    return extractPatchFiles(source);
  }
  return extractObjectPaths(source);
}

function safeRealpath(target) {
  try {
    return realpathSync(target);
  } catch {
    return null;
  }
}

function resolveTargets(candidates, projectRoot, baseDir) {
  const canonicalRoot = safeRealpath(projectRoot);
  if (!canonicalRoot) {
    return [];
  }
  const seen = new Set();
  for (const raw of candidates) {
    const canonical = safeRealpath(path.resolve(baseDir, raw));
    if (!canonical) {
      continue;
    }
    const rel = path.relative(canonicalRoot, canonical);
    if (!rel || rel === '..' || rel.startsWith(`..${path.sep}`) || path.isAbsolute(rel)) {
      continue;
    }
    const posixRel = rel.split(path.sep).join('/');
    const [first] = posixRel.split('/');
    if (IGNORED_DIRS.has(first) || posixRel.startsWith('tools/oxlint/anti-slop/')) {
      continue;
    }
    seen.add(posixRel);
  }
  return [...seen];
}

function snapshotFiles(projectRoot, files) {
  const snapshot = new Map();
  for (const file of files) {
    try {
      snapshot.set(file, readFileSync(path.join(projectRoot, file), 'utf-8'));
    } catch {
      snapshot.set(file, '');
    }
  }
  return snapshot;
}

function snapshotChanged(before, after) {
  for (const [file, content] of before) {
    if (after.get(file) !== content) {
      return true;
    }
  }
  return false;
}

function localBin(projectRoot, name) {
  const full = path.join(projectRoot, 'node_modules', '.bin', name);
  return existsSync(full) ? full : null;
}

function runTool(bin, args, cwd) {
  return spawnSync(bin, args, {
    cwd,
    encoding: 'utf-8',
  });
}

function runOxlint(bin, targets, projectRoot) {
  const before = snapshotFiles(projectRoot, targets);
  let result = runTool(bin, ['--fix', '--quiet', '--', ...targets], projectRoot);
  if (result.error) {
    return result;
  }
  if (snapshotChanged(before, snapshotFiles(projectRoot, targets))) {
    result = runTool(bin, ['--fix', '--quiet', '--', ...targets], projectRoot);
  }
  return result;
}

function runChecks(projectRoot, targets) {
  const lintTargets = targets.filter((file) => LINT_EXT_RE.test(file));
  const formatTargets = targets.filter((file) => FORMAT_EXT_RE.test(file));
  const oxlintBin = localBin(projectRoot, 'oxlint');
  const oxfmtBin = localBin(projectRoot, 'oxfmt');
  let lintFailed = false;
  let lintOutput = '';
  if (oxlintBin && lintTargets.length > 0) {
    const result = runOxlint(oxlintBin, lintTargets, projectRoot);
    if (!result.error && result.status !== 0 && result.status !== null) {
      lintFailed = true;
      lintOutput = [result.stdout, result.stderr].filter(Boolean).join('\n').trim();
    }
  }
  if (oxfmtBin && formatTargets.length > 0) {
    runTool(
      oxfmtBin,
      ['--write', '--no-error-on-unmatched-pattern', '--', ...formatTargets],
      projectRoot,
    );
  }
  return { lintFailed, lintOutput, lintTargets };
}

function emitClean(isAntigravity) {
  if (isAntigravity) {
    process.stdout.write('{}\n');
  }
}

function emitErrors(isAntigravity, targets, output) {
  const detail = output || 'Oxlint reported unfixed errors.';
  if (isAntigravity) {
    const overwriteResult = `File saved, but Oxlint reported errors in ${targets.join(', ')}:\n${detail}`;
    process.stdout.write(`${JSON.stringify({ overwriteResult })}\n`);
    return;
  }
  process.stderr.write(`${detail}\n`);
  process.exitCode = 2;
}

async function main() {
  const agentIndex = process.argv.indexOf('--agent');
  const agentFlag = agentIndex === -1 ? '' : (process.argv[agentIndex + 1] ?? '');
  const payload = parseJson(await readStdin());
  const isObject = payload !== null && typeof payload === 'object';
  const isAntigravity =
    agentFlag === 'antigravity' ||
    (isObject && ('toolCall' in payload || 'hookEventName' in payload));
  if (!isObject || (isAntigravity && payload.error)) {
    emitClean(isAntigravity);
    return;
  }
  const projectRoot = path.resolve(import.meta.dirname, '..');
  const baseDir =
    typeof payload.cwd === 'string' && payload.cwd ? path.resolve(payload.cwd) : projectRoot;
  const targets = resolveTargets(extractCandidates(payload, isAntigravity), projectRoot, baseDir);
  if (targets.length === 0) {
    emitClean(isAntigravity);
    return;
  }
  const { lintFailed, lintOutput, lintTargets } = runChecks(projectRoot, targets);
  if (lintFailed) {
    emitErrors(isAntigravity, lintTargets, lintOutput);
    return;
  }
  emitClean(isAntigravity);
}

await main();
