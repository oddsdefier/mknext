import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import path from 'node:path';

const WRITE_TOOLS = new Set(['write', 'edit']);

function findProjectRoot(startDir) {
  let current = path.resolve(startDir);
  while (true) {
    if (existsSync(path.join(current, 'scripts', 'lint-hook.mjs'))) {
      return current;
    }
    const parent = path.dirname(current);
    if (parent === current || existsSync(path.join(current, '.git'))) {
      return null;
    }
    current = parent;
  }
}

function runLintHook(projectRoot, payload, signal) {
  return new Promise((resolve) => {
    const hookScript = path.join(projectRoot, 'scripts', 'lint-hook.mjs');
    let child;
    try {
      child = spawn(process.execPath, [hookScript], {
        cwd: projectRoot,
        signal,
        stdio: ['pipe', 'ignore', 'pipe'],
      });
    } catch {
      resolve({ code: 0, stderr: '' });
      return;
    }
    let stderr = '';
    child.stderr?.setEncoding('utf-8');
    child.stderr?.on('data', (chunk) => {
      stderr += String(chunk);
    });
    child.on('error', () => {
      resolve({ code: 0, stderr: '' });
    });
    child.on('close', (code) => {
      resolve({ code: code ?? 0, stderr });
    });
    child.stdin?.on('error', () => {});
    child.stdin?.end(`${JSON.stringify(payload)}\n`);
  });
}

export default function mknextLintExtension(pi) {
  pi.on('tool_result', async (event, ctx) => {
    if (event?.isError || !WRITE_TOOLS.has(event?.toolName)) {
      return undefined;
    }
    const filePath = event?.input?.path;
    if (typeof filePath !== 'string' || filePath.length === 0) {
      return undefined;
    }
    const cwd = typeof ctx?.cwd === 'string' && ctx.cwd ? ctx.cwd : process.cwd();
    const projectRoot = findProjectRoot(cwd);
    if (!projectRoot) {
      return undefined;
    }
    const payload = {
      hook_event_name: 'PostToolUse',
      cwd,
      tool_name: event.toolName,
      tool_input: { file_path: filePath },
    };
    const { code, stderr } = await runLintHook(projectRoot, payload, ctx?.signal);
    const detail = stderr.trim();
    if (code !== 2 || !detail) {
      return undefined;
    }
    const content = Array.isArray(event.content) ? event.content : [];
    return {
      content: [
        ...content,
        { type: 'text', text: `File saved, but Oxlint reported errors:\n${detail}` },
      ],
      ...(event.structuredContent !== undefined
        ? { structuredContent: event.structuredContent }
        : {}),
    };
  });
}
