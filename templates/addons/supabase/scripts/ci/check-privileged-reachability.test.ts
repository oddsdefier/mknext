import { existsSync } from 'node:fs';
import { readdir, readFile } from 'node:fs/promises';
import path from 'node:path';

import { describe, expect, it } from 'vitest';

const ADMIN_IMPORT_PATTERN =
  /(?:from\s+['"]|import\s*\(\s*['"])[^'"]*supabase\/admin(?:\.[cm]?[jt]s)?['"]/u;
const CODE_EXTENSION_PATTERN = /\.(?:[cm]?[jt]sx?)$/u;

async function collectCodeFiles(roots: readonly string[]) {
  const files: string[] = [];
  const queue = roots.filter((dir) => existsSync(dir));

  while (queue.length > 0) {
    const current = queue.pop();
    if (!current) {
      continue;
    }
    const entries = await readdir(current, { withFileTypes: true });
    for (const entry of entries) {
      const fullPath = path.join(current, entry.name);
      if (entry.isDirectory()) {
        queue.push(fullPath);
      } else if (entry.isFile() && CODE_EXTENSION_PATTERN.test(entry.name)) {
        files.push(fullPath);
      }
    }
  }

  return files;
}

async function findAdminImports(rootDir: string) {
  const appFiles = await collectCodeFiles([
    path.join(rootDir, 'app'),
    path.join(rootDir, 'src/app'),
  ]);
  const violations: string[] = [];
  for (const file of appFiles) {
    const content = await readFile(file, 'utf-8');
    if (ADMIN_IMPORT_PATTERN.test(content)) {
      violations.push(path.relative(rootDir, file));
    }
  }
  return violations;
}

describe('privileged Supabase admin reachability', () => {
  it('forbids importing lib/supabase/admin from app routes and components', async () => {
    expect.assertions(1);
    const rootDir = path.resolve(import.meta.dirname, '../..');
    expect(await findAdminImports(rootDir)).toStrictEqual([]);
  });
});
