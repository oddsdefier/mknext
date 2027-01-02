#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

chmod +x "$root_dir/tests/fakes/pnpm" "$root_dir/tests/fakes/check-tool"

# Test 1: sync fails outside a project
if "$root_dir/bin/mknext" sync --quiet 2>/dev/null; then
  printf 'FAIL: sync should fail without .mknext marker\n' >&2
  exit 1
fi

mkdir -p "$test_dir/missing-pkg"
printf 'mode=autonomous\n' >"$test_dir/missing-pkg/.mknext"
if (
  cd "$test_dir/missing-pkg"
  "$root_dir/bin/mknext" sync --dry-run --quiet 2>/dev/null
); then
  printf 'FAIL: sync should fail without package.json\n' >&2
  exit 1
fi

# Create a sample project
PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/app" --yes --quiet

# Test 2: sync succeeds in a valid project
(
  cd "$test_dir/app"
  PATH="$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" sync --quiet
)

(
  cd "$test_dir/app"
  printf "old audit\n" >oxlint.audit.config.ts
  printf "old guide\n" >docs/mknext.md
  printf "old skill\n" >.agents/skills/mknext/SKILL.md
  mkdir -p .agents/skills/custom
  printf "custom skill\n" >.agents/skills/custom/SKILL.md
  printf 'custom config\n' >next.config.ts
  printf '{"custom":"typescript"}\n' >tsconfig.json
  printf '// custom vitest config\n' >vitest.config.ts
  node --input-type=module <<'NODE'
import { readFile, writeFile } from 'node:fs/promises';
const knip = JSON.parse(await readFile('knip.json', 'utf8'));
knip.entry = ['scripts/custom-entry.ts'];
knip.ignoreDependencies = [...(knip.ignoreDependencies ?? []), 'custom-pkg'];
knip.ignoreIssues = { ...(knip.ignoreIssues ?? {}), 'custom/file.ts': ['exports'] };
await writeFile('knip.json', `${JSON.stringify(knip, null, 2)}\n`);
NODE
  printf 'export const customUtility = true;\n' >lib/utils.ts
  printf 'custom-output/\n' >>.gitignore
  printf '\npackages:\n  - apps/*\n' >>pnpm-workspace.yaml
  node --input-type=module <<'NODE'
import { readFile, writeFile } from 'node:fs/promises';
const packageData = JSON.parse(await readFile('package.json', 'utf8'));
packageData.scripts.custom = 'node custom.mjs';
packageData.scripts.lint = 'oxlint .';
delete packageData.scripts['lint:audit'];
delete packageData.scripts['lint:audit:app'];
await writeFile('package.json', `${JSON.stringify(packageData, null, 2)}\n`);
NODE
  dry_output=$(PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --dry-run)
  rg -q 'vercel.json' <<<"$dry_output"
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet
  cmp "$root_dir/templates/oxlint.audit.config.ts" oxlint.audit.config.ts
  cmp "$root_dir/templates/docs/mknext.md" docs/mknext.md
  cmp "$root_dir/templates/.agents/skills/mknext/SKILL.md" .agents/skills/mknext/SKILL.md
  grep -qx 'custom skill' .agents/skills/custom/SKILL.md
  grep -q "old audit" .mknext-sync-backups/*/oxlint.audit.config.ts
  grep -q "old guide" .mknext-sync-backups/*/docs/mknext.md
  rg -q '^custom config$' next.config.ts
  rg -q '"custom":"typescript"' tsconfig.json
  rg -q '^// custom vitest config$' vitest.config.ts
  node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const knip = JSON.parse(await readFile('knip.json', 'utf8'));
assert.deepEqual(knip.entry, ['scripts/custom-entry.ts']);
assert.ok(knip.ignoreDependencies.includes('custom-pkg'));
assert.ok(knip.ignoreDependencies.includes('server-only'));
assert.deepEqual(knip.ignoreIssues['custom/file.ts'], ['exports']);
assert.ok(knip.ignoreIssues['vitest.setup.ts']?.includes('files'));
NODE
  rg -q 'customUtility' lib/utils.ts
  rg -q '^custom-output/$' .gitignore
  rg -q '^  - apps/\*$' pnpm-workspace.yaml
  node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
const packageData = JSON.parse(await readFile('package.json', 'utf8'));
assert.equal(packageData.scripts.custom, 'node custom.mjs');
assert.equal(packageData.scripts.lint, 'oxlint --type-aware');
assert.ok(packageData.scripts['lint:audit']?.startsWith('oxlint --type-aware -c oxlint.audit.config.ts'));
assert.ok(packageData.scripts['lint:audit:app']?.startsWith('oxlint --type-aware -c oxlint.audit.config.ts'));
packageData.scripts.lint = 'oxlint --deny-warnings .';
delete packageData.scripts['lint:audit'];
await writeFile('package.json', `${JSON.stringify(packageData, null, 2)}\n`);
NODE
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet
  node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const packageData = JSON.parse(await readFile('package.json', 'utf8'));
assert.equal(packageData.scripts.lint, 'oxlint --deny-warnings .');
assert.equal(packageData.scripts.custom, 'node custom.mjs');
assert.ok(packageData.scripts['lint:audit']?.startsWith('oxlint --type-aware -c oxlint.audit.config.ts'));
NODE
)

# A failed install must leave the old lint stack usable.
(
  cd "$test_dir/app"
  printf 'old lock\n' >pnpm-lock.yaml
  printf 'old audit\n' >oxlint.audit.config.ts
  node -e "const p=require('./package.json'); p.scripts.lint='oxlint .'; require('node:fs').writeFileSync('package.json', JSON.stringify(p))"
  cp package.json "$test_dir/before-sync.json"
  if MKNEXT_FAKE_PNPM_INSTALL_FAIL=1 PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet; then
    printf 'FAIL: sync accepted an installation failure\n' >&2
    exit 1
  fi
  cmp "$test_dir/before-sync.json" package.json
  grep -qx 'old lock' pnpm-lock.yaml
  grep -qx 'old audit' oxlint.audit.config.ts
)

# A failed sync removes tools/oxlint/anti-slop when it was absent before sync.
(
  cp -R "$test_dir/app" "$test_dir/no-antislop"
  cd "$test_dir/no-antislop"
  rm -rf tools .agents/skills/mknext
  if MKNEXT_FAKE_PNPM_INSTALL_FAIL=1 PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet; then
    printf 'FAIL: sync accepted an installation failure\n' >&2
    exit 1
  fi
  [[ ! -e tools/oxlint/anti-slop ]] || {
    printf 'FAIL: sync left tools/oxlint/anti-slop behind after rollback\n' >&2
    exit 1
  }
  [[ ! -e .agents/skills/mknext ]] || {
    printf 'FAIL: sync left .agents/skills/mknext behind after rollback\n' >&2
    exit 1
  }
  grep -qx 'custom skill' .agents/skills/custom/SKILL.md
)

# Test 4: formatter errors fail sync
(
  cd "$test_dir/app"
  mkdir -p node_modules/.bin
  cat >node_modules/.bin/oxfmt <<'SH'
#!/usr/bin/env sh
exit 1
SH
  chmod +x node_modules/.bin/oxfmt
  if PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet 2>/dev/null; then
    printf 'FAIL: sync accepted a formatter failure\n' >&2
    exit 1
  fi
  rm -f node_modules/.bin/oxfmt
)

# Test 5: CI target validation fails on unknown target
(
  cd "$test_dir/app"
  if "$root_dir/bin/mknext" ci --ci invalid-ci --quiet 2>/dev/null; then
    printf 'FAIL: invalid CI target should fail\n' >&2
    exit 1
  fi
)

# Test 6: CI target github runs with fake tools
mkdir -p "$test_dir/app/node_modules/.bin" "$test_dir/bin"
for tool in knip oxlint oxfmt react-doctor vitest tsc; do
  cp "$root_dir/tests/fakes/check-tool" "$test_dir/app/node_modules/.bin/$tool"
done
cp "$root_dir/tests/fakes/check-tool" "$test_dir/bin/gitleaks"
check_log="$test_dir/ci-github.log"
: >"$check_log"

(
  cd "$test_dir/app"
  MKNEXT_CHECK_LOG="$check_log" \
    PATH="$test_dir/bin:$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" ci --ci github --quiet
)

rg -q "^oxlint --type-aware$" "$check_log"
rg -q '^pnpm run build$' "$check_log"

# Test 7: sync rejects destinations that escape through symbolic links
(
  cd "$test_dir/app"
  outside="$test_dir/outside"
  mkdir -p "$outside"
  rm -rf lib
  ln -s "$outside" lib
  if PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet 2>/dev/null; then
    printf 'FAIL: sync followed a destination symbolic link\n' >&2
    exit 1
  fi
  [[ ! -e "$outside/utils.ts" ]] || {
    printf 'FAIL: sync wrote outside the project\n' >&2
    exit 1
  }
)

printf 'PASS: mknext sync and extended ci targets pass checks\n'
