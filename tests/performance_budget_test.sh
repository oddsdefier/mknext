#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
cleanup() {
  chmod -R u+rwx "$test_dir" 2>/dev/null || true
  rm -rf "$test_dir"
}
trap cleanup EXIT

chmod +x "$root_dir/tests/fakes/pnpm" "$root_dir/tests/fakes/check-tool"
export MKNEXT_ENABLE_CLAUDE_GUARD=0

check_log="$test_dir/create-backend.log"
: >"$check_log"
MKNEXT_CHECK_LOG="$check_log" \
  PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/app" --backend supabase --yes --quiet

add_count=$(grep -c '^pnpm add ' "$check_log")
[[ "$add_count" -eq 2 ]] || {
  printf 'FAIL: expected 2 pnpm add calls for create --backend, got %s\n' "$add_count" >&2
  exit 1
}

mkdir -p "$test_dir/app/node_modules/.bin" "$test_dir/bin"
for tool in knip oxlint oxfmt react-doctor vitest tsc; do
  cp "$root_dir/tests/fakes/check-tool" "$test_dir/app/node_modules/.bin/$tool"
done
cp "$root_dir/tests/fakes/check-tool" "$test_dir/bin/gitleaks"

mkdir -p "$test_dir/app/components/perf" "$test_dir/app/node_modules/fake-pkg"
for ((i = 1; i <= 300; i++)); do
  if ((i % 3 == 0)); then
    printf "'use client';\nexport const v%d = %d;\n" "$i" "$i" >"$test_dir/app/components/perf/c$i.tsx"
  else
    printf "export const v%d = %d;\n" "$i" "$i" >"$test_dir/app/components/perf/c$i.tsx"
  fi
done
printf "'use client';\nexport const leak = process.env.NEXT_PUBLIC_API_SECRET;\n" \
  >"$test_dir/app/node_modules/fake-pkg/leak.tsx"

real_grep=$(command -v grep)
grep_log="$test_dir/grep.log"
: >"$grep_log"
cat >"$test_dir/bin/grep" <<EOF
#!/usr/bin/env bash
printf '1\n' >>"$grep_log"
exec "$real_grep" "\$@"
EOF
chmod +x "$test_dir/bin/grep"

(
  cd "$test_dir/app"
  MKNEXT_CHECK_LOG="$test_dir/audit.log" \
    PATH="$test_dir/bin:$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" audit --quiet
)
grep_calls=$(wc -l <"$grep_log" | tr -d ' ')
((grep_calls <= 15)) || {
  printf 'FAIL: audit spawned %s grep calls for 300 files (budget <= 15)\n' "$grep_calls" >&2
  exit 1
}
rm -f "$test_dir/bin/grep"

printf "'use client';\nexport const leak = process.env.DATABASE_URL;\n" \
  >"$test_dir/app/components/perf/leaky.tsx"
if (
  cd "$test_dir/app"
  MKNEXT_CHECK_LOG="$test_dir/audit.log" \
    PATH="$test_dir/bin:$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" audit --quiet 2>/dev/null
); then
  printf 'FAIL: batched audit missed client secret leak\n' >&2
  exit 1
fi
rm -f "$test_dir/app/components/perf/leaky.tsx"

real_node=$(command -v node)
node_log="$test_dir/node.log"
: >"$node_log"
cat >"$test_dir/bin/node" <<EOF
#!/usr/bin/env bash
printf '1\n' >>"$node_log"
exec "$real_node" "\$@"
EOF
chmod +x "$test_dir/bin/node"

(
  cd "$test_dir/app"
  MKNEXT_CHECK_LOG="$test_dir/sync.log" \
    PATH="$test_dir/bin:$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" sync --quiet
)
sync_node_calls=$(wc -l <"$node_log" | tr -d ' ')
((sync_node_calls <= 3)) || {
  printf 'FAIL: sync (+backend) spawned %s node processes (budget <= 3)\n' "$sync_node_calls" >&2
  exit 1
}

sed '/^backend=/d' "$test_dir/app/.mknext" >"$test_dir/app/.mknext.tmp"
mv "$test_dir/app/.mknext.tmp" "$test_dir/app/.mknext"
: >"$node_log"
(
  cd "$test_dir/app"
  MKNEXT_CHECK_LOG="$test_dir/sync.log" \
    PATH="$test_dir/bin:$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" sync --quiet
)
base_sync_node_calls=$(wc -l <"$node_log" | tr -d ' ')
((base_sync_node_calls <= 3)) || {
  printf 'FAIL: base sync spawned %s node processes (budget <= 3)\n' "$base_sync_node_calls" >&2
  exit 1
}
rm -f "$test_dir/bin/node"

if [[ "$(id -u)" -ne 0 ]]; then
  mkdir -p "$test_dir/app/components/unreadable"
  chmod 000 "$test_dir/app/components/unreadable"
  node --input-type=module - "$root_dir/lib/class-utilities.mjs" "$test_dir/app" <<'NODE'
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

const [modulePath, appDir] = process.argv.slice(2);
const { planClassUtilities } = await import(pathToFileURL(modulePath).href);
const data = JSON.parse(await readFile(`${appDir}/package.json`, 'utf8'));
const { updates, needsCnfast } = await planClassUtilities(appDir, data);
assert.equal(updates.size, 0);
assert.equal(needsCnfast, false);
NODE
  chmod 700 "$test_dir/app/components/unreadable"
  rmdir "$test_dir/app/components/unreadable"
fi

printf 'PASS: performance regression budgets hold\n'
