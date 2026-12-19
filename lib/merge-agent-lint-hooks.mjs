import { existsSync, lstatSync, realpathSync } from 'node:fs';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const ULTRACITE_HOOK_COMMAND = 'pnpm exec ultracite fix --hook';
export const NPM_ULTRACITE_HOOK_COMMAND = 'npm exec --yes=false -- ultracite fix --hook';
export const PREVIOUS_CLAUDE_SCRIPT_COMMAND = 'node "${CLAUDE_PROJECT_DIR}/scripts/lint-hook.mjs"';
export const PREVIOUS_CODEX_SCRIPT_COMMAND =
  'node "$(git rev-parse --show-toplevel 2>/dev/null || pwd)/scripts/lint-hook.mjs"';
export const CLAUDE_SCHEMA = 'https://json.schemastore.org/claude-code-settings.json';
export const CLAUDE_HOOK_MATCHER = 'Write|Edit';
export const CLAUDE_HOOK_COMMAND = ULTRACITE_HOOK_COMMAND;
export const CODEX_HOOK_MATCHER = 'apply_patch';
export const CODEX_HOOK_COMMAND = ULTRACITE_HOOK_COMMAND;
export const ANTIGRAVITY_HOOK_KEY = 'mknext-lint';
export const ANTIGRAVITY_HOOK_MATCHER =
  'write_file|edit_file|write_to_file|replace_file_content|multi_replace_file_content';
export const ANTIGRAVITY_HOOK_COMMAND = 'node ../scripts/lint-hook.mjs --agent antigravity';

const MANAGED_CLAUDE_POST_COMMANDS = new Set([
  ULTRACITE_HOOK_COMMAND,
  NPM_ULTRACITE_HOOK_COMMAND,
  PREVIOUS_CLAUDE_SCRIPT_COMMAND,
]);
const MANAGED_CODEX_POST_COMMANDS = new Set([
  ULTRACITE_HOOK_COMMAND,
  NPM_ULTRACITE_HOOK_COMMAND,
  PREVIOUS_CODEX_SCRIPT_COMMAND,
]);

export const MANAGED_HOOK_FILES = [
  '.claude/settings.json',
  '.codex/hooks.json',
  '.agents/hooks.json',
];

function isPathSafe(targetDir, relativePath) {
  let current = targetDir;
  for (const segment of relativePath.split('/')) {
    current = path.join(current, segment);
    try {
      if (lstatSync(current).isSymbolicLink()) return false;
    } catch (error) {
      if (error.code !== 'ENOENT') throw error;
    }
  }
  return true;
}

async function readJsonFile(filePath, fallback) {
  if (!existsSync(filePath)) return { existed: false, before: null, data: structuredClone(fallback) };
  const raw = await readFile(filePath, 'utf8');
  const parsed = JSON.parse(raw);
  return { existed: true, before: JSON.stringify(parsed), data: parsed };
}

function stripPostToolUseCommands(hooksObj, commandsToRemove) {
  if (!hooksObj || !Array.isArray(hooksObj.PostToolUse)) return false;
  let changed = false;
  const next = [];
  for (const entry of hooksObj.PostToolUse) {
    if (!entry || typeof entry !== 'object' || !Array.isArray(entry.hooks)) {
      next.push(entry);
      continue;
    }
    const filtered = entry.hooks.filter(
      (hook) => !(hook?.type === 'command' && commandsToRemove.has(hook?.command)),
    );
    if (filtered.length !== entry.hooks.length) changed = true;
    if (filtered.length > 0) {
      next.push(filtered.length === entry.hooks.length ? entry : { ...entry, hooks: filtered });
    }
  }
  if (changed) {
    if (next.length > 0) hooksObj.PostToolUse = next;
    else delete hooksObj.PostToolUse;
  }
  return changed;
}

export function stripDuplicateLocalPostToolUse(hooksObj) {
  return stripPostToolUseCommands(hooksObj, MANAGED_CLAUDE_POST_COMMANDS);
}

export function stripPreviousCodexScriptPostToolUse(hooksObj) {
  return stripPostToolUseCommands(hooksObj, new Set([PREVIOUS_CODEX_SCRIPT_COMMAND]));
}

function ensurePostToolUseHook(hooksObj, matcher, command, managedCommands) {
  const stale = new Set([...managedCommands].filter((cmd) => cmd !== command));
  if (stale.size > 0) stripPostToolUseCommands(hooksObj, stale);
  hooksObj.PostToolUse = Array.isArray(hooksObj.PostToolUse) ? hooksObj.PostToolUse : [];
  const exists = hooksObj.PostToolUse.some(
    (entry) =>
      entry?.matcher === matcher &&
      (entry.hooks ?? []).some((hook) => hook?.type === 'command' && hook?.command === command),
  );
  if (!exists) {
    hooksObj.PostToolUse.push({
      matcher,
      hooks: [{ type: 'command', command }],
    });
  }
}

export async function isCodexHooksLintOnly(filePath) {
  try {
    if (lstatSync(filePath).isSymbolicLink()) return false;
    const data = JSON.parse(await readFile(filePath, 'utf8'));
    if (!data || typeof data !== 'object' || Array.isArray(data)) return false;
    if (Object.keys(data).length !== 1 || !Object.hasOwn(data, 'hooks')) return false;
    const hooks = data.hooks;
    if (!hooks || typeof hooks !== 'object' || Array.isArray(hooks)) return false;
    if (Object.keys(hooks).length !== 1 || !Array.isArray(hooks.PostToolUse)) return false;
    if (hooks.PostToolUse.length !== 1) return false;
    const [entry] = hooks.PostToolUse;
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) return false;
    const entryKeys = Object.keys(entry);
    if (entryKeys.length !== 2 || entry.matcher !== CODEX_HOOK_MATCHER || !Array.isArray(entry.hooks)) {
      return false;
    }
    if (entry.hooks.length !== 1) return false;
    const [hook] = entry.hooks;
    if (!hook || typeof hook !== 'object' || Array.isArray(hook)) return false;
    return (
      Object.keys(hook).length === 2 &&
      hook.type === 'command' &&
      MANAGED_CODEX_POST_COMMANDS.has(hook.command)
    );
  } catch {
    return false;
  }
}

export async function planAgentLintHooks(
  targetDir,
  { skipSymlinks = false, packageManager = 'pnpm', useUltracite = true } = {},
) {
  const updates = new Map();
  const skipped = [];
  const ultraciteCommand =
    packageManager === 'npm' ? NPM_ULTRACITE_HOOK_COMMAND : ULTRACITE_HOOK_COMMAND;
  const claudeCommand = useUltracite ? ultraciteCommand : PREVIOUS_CLAUDE_SCRIPT_COMMAND;
  const codexCommand = useUltracite ? ultraciteCommand : PREVIOUS_CODEX_SCRIPT_COMMAND;

  const checkSafe = (rel) => {
    if (isPathSafe(targetDir, rel)) return true;
    if (skipSymlinks) {
      skipped.push(rel);
      return false;
    }
    throw new Error(`hook path cannot be a symbolic link: ${rel}`);
  };

  if (checkSafe('.claude/settings.json')) {
    const filePath = path.join(targetDir, '.claude/settings.json');
    const { existed, before, data } = await readJsonFile(filePath, {});
    if (!data.$schema) data.$schema = CLAUDE_SCHEMA;
    data.hooks = data.hooks || {};
    ensurePostToolUseHook(data.hooks, CLAUDE_HOOK_MATCHER, claudeCommand, MANAGED_CLAUDE_POST_COMMANDS);
    if (!existed || JSON.stringify(data) !== before) {
      updates.set('.claude/settings.json', `${JSON.stringify(data, null, 2)}\n`);
    }
  }

  if (checkSafe('.claude/settings.local.json')) {
    const localPath = path.join(targetDir, '.claude/settings.local.json');
    if (existsSync(localPath)) {
      const { before, data } = await readJsonFile(localPath, {});
      if (stripDuplicateLocalPostToolUse(data.hooks) && JSON.stringify(data) !== before) {
        updates.set('.claude/settings.local.json', `${JSON.stringify(data, null, 2)}\n`);
      }
    }
  }

  if (checkSafe('.codex/hooks.json')) {
    const filePath = path.join(targetDir, '.codex/hooks.json');
    const { existed, before, data } = await readJsonFile(filePath, { hooks: {} });
    data.hooks = data.hooks || {};
    ensurePostToolUseHook(data.hooks, CODEX_HOOK_MATCHER, codexCommand, MANAGED_CODEX_POST_COMMANDS);
    if (!existed || JSON.stringify(data) !== before) {
      updates.set('.codex/hooks.json', `${JSON.stringify(data, null, 2)}\n`);
    }
  }

  if (checkSafe('.agents/hooks.json')) {
    const filePath = path.join(targetDir, '.agents/hooks.json');
    const { existed, before, data } = await readJsonFile(filePath, {});
    const desired = {
      PostToolUse: [
        {
          matcher: ANTIGRAVITY_HOOK_MATCHER,
          hooks: [
            {
              type: 'command',
              command: ANTIGRAVITY_HOOK_COMMAND,
              timeout: 15,
            },
          ],
        },
      ],
    };
    if (JSON.stringify(data[ANTIGRAVITY_HOOK_KEY]) !== JSON.stringify(desired)) {
      data[ANTIGRAVITY_HOOK_KEY] = desired;
    }
    if (!existed || JSON.stringify(data) !== before) {
      updates.set('.agents/hooks.json', `${JSON.stringify(data, null, 2)}\n`);
    }
  }

  return { updates, skipped };
}

export async function verifyAgentLintHooks(targetDir) {
  const missing = [];
  if (!isPathSafe(targetDir, 'scripts/lint-hook.mjs') || !existsSync(path.join(targetDir, 'scripts/lint-hook.mjs'))) {
    missing.push('scripts/lint-hook.mjs');
  }
  const checkPost = async (rel, matcher, command, nestedKey = null) => {
    const full = path.join(targetDir, rel);
    if (!isPathSafe(targetDir, rel) || !existsSync(full)) {
      missing.push(rel);
      return;
    }
    try {
      const data = JSON.parse(await readFile(full, 'utf8'));
      const entries = nestedKey ? data?.[nestedKey]?.PostToolUse : data?.hooks?.PostToolUse;
      const found = (entries ?? []).some(
        (entry) =>
          entry?.matcher === matcher &&
          (entry.hooks ?? []).some((hook) => hook?.type === 'command' && hook?.command === command),
      );
      if (!found) missing.push(rel);
    } catch {
      missing.push(rel);
    }
  };
  await checkPost('.claude/settings.json', CLAUDE_HOOK_MATCHER, CLAUDE_HOOK_COMMAND);
  await checkPost('.codex/hooks.json', CODEX_HOOK_MATCHER, CODEX_HOOK_COMMAND);
  await checkPost('.agents/hooks.json', ANTIGRAVITY_HOOK_MATCHER, ANTIGRAVITY_HOOK_COMMAND, ANTIGRAVITY_HOOK_KEY);
  const piRel = '.pi/extensions/mknext-lint.js';
  if (!isPathSafe(targetDir, piRel) || !existsSync(path.join(targetDir, piRel))) {
    missing.push(piRel);
  }
  return { ok: missing.length === 0, missing };
}

function isMainModule() {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(fileURLToPath(import.meta.url)) === realpathSync(process.argv[1]);
  } catch {
    return false;
  }
}

if (isMainModule()) {
  const [mode, target] = process.argv.slice(2);
  if (mode === '--apply' && target) {
    const { updates, skipped } = await planAgentLintHooks(target, { skipSymlinks: true });
    for (const rel of skipped) {
      console.error(`Skipped lint hook config: path cannot be a symbolic link: ${rel}`);
    }
    for (const [rel, content] of updates) {
      const full = path.join(target, rel);
      await mkdir(path.dirname(full), { recursive: true });
      await writeFile(full, content);
    }
  } else if (mode === '--verify' && target) {
    const result = await verifyAgentLintHooks(target);
    if (!result.ok) {
      process.stdout.write(`${result.missing.join(', ')}\n`);
      process.exitCode = 1;
    }
  } else if (mode === '--is-codex-lint-only' && target) {
    const lintOnly = await isCodexHooksLintOnly(target);
    process.exitCode = lintOnly ? 0 : 1;
  } else {
    console.error('Usage: node merge-agent-lint-hooks.mjs <--apply|--verify|--is-codex-lint-only> <path>');
    process.exitCode = 1;
  }
}
