import { copyFile, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const rootDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const checkOnly = process.argv.includes('--check');

const templateToRootFiles = [
  'scripts/git-hooks/config.sh',
  'scripts/git-hooks/lib.sh',
  'scripts/git-hooks/commit-msg.sh',
  'scripts/git-hooks/pre-push.sh',
  '.husky/commit-msg',
  '.husky/pre-push',
  '.github/pull_request_template.md',
  '.github/workflows/pr-governance.yml',
  '.github/workflows/strip-ai-pr-body.yml',
];

const mismatches = [];

const guidePath = path.join(rootDir, 'docs/mknext.md');
const guide = await readFile(guidePath, 'utf-8');
const templateGuidePath = path.join(rootDir, 'templates/docs/mknext.md');
const skillPath = path.join(rootDir, '.agents/skills/mknext/SKILL.md');
const templateSkillPath = path.join(rootDir, 'templates/.agents/skills/mknext/SKILL.md');

const currentSkill = await readFile(skillPath, 'utf-8');
const frontmatterMatch = /^---\n[\s\S]*?\n---\n\n/.exec(currentSkill);
if (!frontmatterMatch) {
  throw new Error('.agents/skills/mknext/SKILL.md is missing valid YAML frontmatter');
}
const expectedSkill = `${frontmatterMatch[0]}${guide}`;

for (const [targetPath, expected] of [
  [templateGuidePath, guide],
  [skillPath, expectedSkill],
  [templateSkillPath, expectedSkill],
]) {
  const actual = await readFile(targetPath, 'utf-8').catch(() => '');
  if (actual !== expected) {
    if (checkOnly) {
      mismatches.push(path.relative(rootDir, targetPath));
    } else {
      await writeFile(targetPath, expected);
    }
  }
}

for (const rel of templateToRootFiles) {
  const srcPath = path.join(rootDir, 'templates', rel);
  const dstPath = path.join(rootDir, rel);
  const [src, dst] = await Promise.all([
    readFile(srcPath, 'utf-8'),
    readFile(dstPath, 'utf-8').catch(() => ''),
  ]);
  if (src !== dst) {
    if (checkOnly) {
      mismatches.push(`${rel} differs from templates/${rel}`);
    } else {
      await copyFile(srcPath, dstPath);
    }
  }
}

if (mismatches.length > 0) {
  console.error(
    `Shared files are out of sync (${mismatches.join(', ')}). Run: pnpm run sync:shared`,
  );
  process.exit(1);
}
