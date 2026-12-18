#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export MKNEXT_PINNED=1
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

chmod +x "$root_dir/tests/fakes/corepack" "$root_dir/tests/fakes/pnpm" "$root_dir/tests/fakes/check-tool"
export MKNEXT_CHECK_LOG="$test_dir/checks.log"
: >"$MKNEXT_CHECK_LOG"

# 1. Invalid add arguments exit with code 2.
set +o errexit
"$root_dir/bin/mknext" add 2>/dev/null
status_missing=$?
"$root_dir/bin/mknext" add unknown 2>/dev/null
status_unknown=$?
set -o errexit
[[ $status_missing -eq 2 ]] || { printf 'FAIL: expected exit 2 for missing addon\n' >&2; exit 1; }
[[ $status_unknown -eq 2 ]] || { printf 'FAIL: expected exit 2 for unknown addon\n' >&2; exit 1; }

# 2. Default create stays database-agnostic and dry-run keeps 20/20 steps.
dry_out=$("$root_dir/bin/mknext" create --name "$test_dir/dry-app" --supabase --dry-run --yes --quiet)
rg -q '^DRY RUN 20/20 ' <<<"$dry_out"
[[ ! -e "$test_dir/dry-app" ]]

PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/base-app" --yes --quiet

node --input-type=module - "$test_dir/base-app" <<'NODE'
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
const app = process.argv[2];
const pkg = JSON.parse(readFileSync(path.join(app, 'package.json'), 'utf8'));
assert.equal(pkg.dependencies['@supabase/supabase-js'], undefined);
assert.equal(pkg.dependencies['@supabase/ssr'], undefined);
assert.equal(pkg.devDependencies.supabase, undefined);
assert.equal(existsSync(path.join(app, 'proxy.ts')), false);
NODE

# 3. mknext add supabase --dry-run leaves project untouched.
(
  cd "$test_dir/base-app"
  cp package.json "$test_dir/pkg.before.json"
  cp .mknext "$test_dir/mknext.before"
  dry_add=$(PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" add supabase --dry-run)
  rg -q 'proxy\.ts' <<<"$dry_add"
  cmp -s "$test_dir/pkg.before.json" package.json
  cmp -s "$test_dir/mknext.before" .mknext
  [[ ! -e proxy.ts ]]
)

# 4. Failed pnpm install rolls back all added Supabase files.
(
  cd "$test_dir/base-app"
  if MKNEXT_FAKE_PNPM_INSTALL_FAIL=1 PATH="$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" add supabase --quiet 2>/dev/null; then
    printf 'FAIL: add supabase accepted install failure\n' >&2
    exit 1
  fi
  cmp -s "$test_dir/pkg.before.json" package.json
  cmp -s "$test_dir/mknext.before" .mknext
  [[ ! -e proxy.ts ]]
  [[ ! -e lib/supabase/admin.ts ]]
  [[ ! -e .github/workflows/supabase.yml ]]
)

# 5. mknext add supabase installs files, pins, scripts, knip rules, and marker.
(
  cd "$test_dir/base-app"
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" add supabase --quiet
  node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
const pkg = JSON.parse(readFileSync('package.json', 'utf8'));
assert.equal(pkg.dependencies['@supabase/supabase-js'], '2.120.0');
assert.equal(pkg.dependencies['@supabase/ssr'], '0.12.7');
assert.equal(pkg.dependencies.zod, '4.6.7');
assert.equal(pkg.dependencies['server-only'], '0.0.1');
assert.equal(pkg.devDependencies.supabase, '3.6.0');
assert.equal(pkg.scripts['db:lint'], 'supabase db lint --schema public --fail-on warning');
assert.equal(pkg.scripts['db:advisors'], 'supabase db advisors --type security --fail-on error');
assert.equal(pkg.scripts['db:test'], 'supabase test db');
const knip = JSON.parse(readFileSync('knip.json', 'utf8'));
assert.ok(knip.entry?.includes('lib/supabase/admin.ts'));
assert.ok(knip.ignoreIssues['lib/supabase/admin.ts']?.includes('exports'));
const envExample = readFileSync('.env.example', 'utf8');
assert.match(envExample, /NEXT_PUBLIC_SUPABASE_URL=/);
assert.match(envExample, /SUPABASE_SECRET_KEY=/);
const marker = readFileSync('.mknext', 'utf8');
assert.match(marker, /^addons=supabase$/m);
for (const file of [
  'proxy.ts',
  'lib/env.client.ts',
  'lib/env.server.ts',
  'lib/supabase/client.ts',
  'lib/supabase/server.ts',
  'lib/supabase/admin.ts',
  'supabase/migrations/00000000000000_prelude.sql',
  '.github/workflows/supabase.yml',
  'docs/SUPABASE-SECURITY.md',
  'scripts/ci/check-privileged-reachability.test.ts',
]) {
  assert.ok(existsSync(file), `missing ${file}`);
}
NODE

  # Idempotency: user edits to starter files stay intact on repeat add and sync.
  printf '\n// custom proxy comment\n' >>proxy.ts
  printf 'stale workflow\n' >.github/workflows/supabase.yml
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" add supabase --quiet
  rg -q '^// custom proxy comment$' proxy.ts
  cmp -s "$root_dir/templates/addons/supabase/.github/workflows/supabase.yml" .github/workflows/supabase.yml

  printf 'stale doc\n' >docs/SUPABASE-SECURITY.md
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet
  rg -q '^addons=supabase$' .mknext
  cmp -s "$root_dir/templates/docs/SUPABASE-SECURITY.md" docs/SUPABASE-SECURITY.md
  rg -q '^// custom proxy comment$' proxy.ts

  # Audit passes with Supabase addon files and workflow in place.
  mkdir -p node_modules/.bin "$test_dir/bin"
  ln -sf "$(command -v node)" "$test_dir/bin/node"
  cp "$root_dir/tests/fakes/check-tool" "$test_dir/bin/gitleaks"
  PATH="$test_dir/bin:$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" audit --quiet
)

# 6. mknext create --supabase scaffolds the full stack in one command.
PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/supa-app" --supabase --yes --quiet

[[ -f "$test_dir/supa-app/proxy.ts" ]]
[[ -f "$test_dir/supa-app/lib/supabase/admin.ts" ]]
[[ -f "$test_dir/supa-app/.github/workflows/supabase.yml" ]]
[[ -f "$test_dir/supa-app/docs/SUPABASE-SECURITY.md" ]]
rg -q '^addons=supabase$' "$test_dir/supa-app/.mknext"

# 7. configure-main-protection.sh supports --check flag.
mkdir -p "$test_dir/ghbin"
cat >"$test_dir/ghbin/gh" <<'SH'
#!/usr/bin/env bash
cat
SH
chmod +x "$test_dir/ghbin/gh"
prot_out=$(PATH="$test_dir/ghbin:$PATH" "$test_dir/supa-app/scripts/configure-main-protection.sh" owner/repo --check supabase)
rg -q '"context": "supabase"' <<<"$prot_out"
rg -q '"context": "security"' <<<"$prot_out"
rg -q '"context": "quality"' <<<"$prot_out"

printf 'PASS: Supabase addon create, add, sync, rollback, and audit checks pass\n'
