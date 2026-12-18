#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

mkdir -p "$test_dir/app/scripts" "$test_dir/app/.agents" "$test_dir/app/src/sub" "$test_dir/app/node_modules/.bin"
cp "$root_dir/templates/scripts/lint-hook.mjs" "$test_dir/app/scripts/lint-hook.mjs"
printf 'export const outside = 1;\n' >"$test_dir/outside.ts"
printf 'export const a = 1;\n' >"$test_dir/app/src/sub/item.ts"
printf 'export const b = 2;\n' >"$test_dir/app/src/clean.ts"

cat >"$test_dir/app/node_modules/.bin/oxlint" <<'SH'
#!/usr/bin/env bash
set -o errexit
printf 'oxlint %s\n' "$*" >>"$HOOK_LOG"
target="${@: -1}"
if [[ "${HOOK_CASCADE:-0}" == 1 ]]; then
  printf 'export const changed = 1;\n' >"$target"
  if [[ -f "$HOOK_FLAG" ]]; then
    exit 0
  fi
  : >"$HOOK_FLAG"
  printf 'export const changed = 0;\n' >"$target"
  exit 0
fi
if [[ "${HOOK_MODE:-clean}" == error ]]; then
  printf 'fake-rule: bad code\n'
  exit 1
fi
exit 0
SH
cat >"$test_dir/app/node_modules/.bin/oxfmt" <<'SH'
#!/usr/bin/env bash
printf 'oxfmt %s\n' "$*" >>"$HOOK_LOG"
exit 0
SH
chmod +x "$test_dir/app/node_modules/.bin/oxlint" "$test_dir/app/node_modules/.bin/oxfmt"

export HOOK_LOG="$test_dir/hook.log"
export HOOK_FLAG="$test_dir/cascade.flag"

# 1. Claude PostToolUse clean file -> exit 0, 1x oxlint + 1x oxfmt
: >"$HOOK_LOG"
printf '{"hook_event_name":"PostToolUse","tool_name":"Write","tool_input":{"file_path":"src/clean.ts"}}\n' \
  | node "$test_dir/app/scripts/lint-hook.mjs"
[[ $(grep -c '^oxlint ' "$HOOK_LOG") -eq 1 ]]
[[ $(grep -c '^oxfmt ' "$HOOK_LOG") -eq 1 ]]

# 2. Claude PostToolUse error -> exit 2, stderr reported, still only 1x oxlint
: >"$HOOK_LOG"
set +o errexit
err_out=$(HOOK_MODE=error printf '{"hook_event_name":"PostToolUse","tool_name":"Edit","tool_input":{"file_path":"src/clean.ts"}}\n' \
  | HOOK_MODE=error node "$test_dir/app/scripts/lint-hook.mjs" 2>&1)
err_code=$?
set -o errexit
[[ $err_code -eq 2 ]]
grep -Fq 'fake-rule: bad code' <<<"$err_out"
[[ $(grep -c '^oxlint ' "$HOOK_LOG") -eq 1 ]]

# 3. Codex apply_patch from subdir via payload.cwd -> resolves relative path
: >"$HOOK_LOG"
printf '{"hook_event_name":"PostToolUse","cwd":"%s","tool_name":"apply_patch","tool_input":{"command":"*** Begin Patch\\n*** Update File: item.ts\\n*** End Patch"}}\n' \
  "$test_dir/app/src/sub" \
  | node "$test_dir/app/scripts/lint-hook.mjs"
grep -Fq 'oxlint --fix --quiet -- src/sub/item.ts' "$HOOK_LOG"

# 4. Antigravity PostToolUse run from .agents/ cwd -> JSON {} on clean, overwriteResult on error
: >"$HOOK_LOG"
agy_clean=$(cd "$test_dir/app/.agents" && printf '{"hookEventName":"PostToolUse","cwd":"%s","toolCall":{"name":"write_file","args":{"Path":"%s"}}}\n' \
  "$test_dir/app" "$test_dir/app/src/clean.ts" \
  | node ../scripts/lint-hook.mjs --agent antigravity)
[[ "$agy_clean" == '{}' ]]

agy_err=$(cd "$test_dir/app/.agents" && printf '{"hookEventName":"PostToolUse","cwd":"%s","toolCall":{"name":"edit_file","args":{"Path":"%s"}}}\n' \
  "$test_dir/app" "$test_dir/app/src/clean.ts" \
  | HOOK_MODE=error node ../scripts/lint-hook.mjs --agent antigravity)
node -e 'const d = JSON.parse(process.argv[1]); if (!d.overwriteResult.includes("fake-rule: bad code")) process.exit(1);' "$agy_err"

# 5. Cascading fix triggers 2nd oxlint pass only when content changes
: >"$HOOK_LOG"
rm -f "$HOOK_FLAG"
printf '{"hook_event_name":"PostToolUse","tool_name":"Write","tool_input":{"file_path":"src/clean.ts"}}\n' \
  | HOOK_CASCADE=1 node "$test_dir/app/scripts/lint-hook.mjs"
[[ $(grep -c '^oxlint ' "$HOOK_LOG") -eq 2 ]]

# 6. Path outside project root is ignored
: >"$HOOK_LOG"
printf '{"hook_event_name":"PostToolUse","tool_name":"Write","tool_input":{"file_path":"%s"}}\n' "$test_dir/outside.ts" \
  | node "$test_dir/app/scripts/lint-hook.mjs"
[[ ! -s "$HOOK_LOG" ]]

# 7. Pi extension delegates tool_result write/edit to scripts/lint-hook.mjs
mkdir -p "$test_dir/app/.pi/extensions"
printf '{"type":"module"}\n' >"$test_dir/app/package.json"
cp "$root_dir/templates/.pi/extensions/mknext-lint.js" "$test_dir/app/.pi/extensions/mknext-lint.js"
node --input-type=module - "$test_dir/app" <<'NODE'
import assert from 'node:assert/strict';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const app = process.argv[2];
const { default: register } = await import(pathToFileURL(path.join(app, '.pi/extensions/mknext-lint.js')));
let handler;
register({
  on(event, fn) {
    if (event === 'tool_result') handler = fn;
  },
});
assert.ok(handler);
const ctx = { cwd: path.join(app, 'src/sub') };
assert.equal(await handler({ toolName: 'read', input: { path: 'item.ts' }, content: [] }, ctx), undefined);
assert.equal(await handler({ toolName: 'write', isError: true, input: { path: 'item.ts' }, content: [] }, ctx), undefined);
assert.equal(await handler({ toolName: 'write', input: { path: 'item.ts' }, content: [{ type: 'text', text: 'ok' }] }, ctx), undefined);

process.env.HOOK_MODE = 'error';
const patched = await handler(
  { toolName: 'edit', input: { path: 'item.ts' }, content: [{ type: 'text', text: 'ok' }] },
  ctx,
);
delete process.env.HOOK_MODE;
assert.equal(patched.content.length, 2);
assert.equal(patched.content[0].text, 'ok');
assert.ok(patched.content[1].text.includes('fake-rule: bad code'));
NODE

# 8. Missing binaries exit 0 cleanly (and emit {} for Antigravity)
rm -rf "$test_dir/app/node_modules"
agy_nobin=$(cd "$test_dir/app/.agents" && printf '{"hookEventName":"PostToolUse","cwd":"%s","toolCall":{"name":"write_file","args":{"Path":"%s"}}}\n' \
  "$test_dir/app" "$test_dir/app/src/clean.ts" \
  | node ../scripts/lint-hook.mjs --agent antigravity)
[[ "$agy_nobin" == '{}' ]]

printf 'PASS: scripts/lint-hook.mjs handles Claude, Codex, Antigravity, cascade, and safety\n'
