#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export MKNEXT_ENABLE_CLAUDE_GUARD=0
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

chmod +x "$root_dir/tests/fakes/corepack" "$root_dir/tests/fakes/pnpm" "$root_dir/tests/fakes/check-tool"
export MKNEXT_CHECK_LOG="$test_dir/checks.log"
: >"$MKNEXT_CHECK_LOG"

set +o errexit
"$root_dir/bin/mknext" add 2>/dev/null
status_missing=$?
"$root_dir/bin/mknext" add unknown 2>/dev/null
status_unknown=$?
"$root_dir/bin/mknext" add supabase --agent invalid 2>/dev/null
status_bad_agent=$?
"$root_dir/bin/mknext" create --name "$test_dir/bad" --backend invalid --yes --quiet 2>/dev/null
status_bad_create_backend=$?
"$root_dir/bin/mknext" create --name "$test_dir/bad2" --agent invalid --yes --quiet 2>/dev/null
status_bad_create_agent=$?
set -o errexit
[[ $status_missing -eq 2 ]] || { printf 'FAIL: expected exit 2 for missing backend\n' >&2; exit 1; }
[[ $status_unknown -eq 2 ]] || { printf 'FAIL: expected exit 2 for unknown backend\n' >&2; exit 1; }
[[ $status_bad_agent -eq 2 ]] || { printf 'FAIL: expected exit 2 for invalid add --agent\n' >&2; exit 1; }
[[ $status_bad_create_backend -eq 2 ]] || { printf 'FAIL: expected exit 2 for invalid create --backend\n' >&2; exit 1; }
[[ $status_bad_create_agent -eq 2 ]] || { printf 'FAIL: expected exit 2 for invalid create --agent\n' >&2; exit 1; }

dry_out=$("$root_dir/bin/mknext" create --name "$test_dir/dry-app" --backend firebase --dry-run --yes --quiet)
rg -q '^DRY RUN 20/20 ' <<<"$dry_out"
[[ ! -e "$test_dir/dry-app" ]]

PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/base-app" --yes --quiet

if rg -q '^backend=' "$test_dir/base-app/.mknext"; then
  printf 'FAIL: default create wrote a backend entry\n' >&2
  exit 1
fi
[[ ! -d "$test_dir/base-app/.agents/skills/setup-supabase" ]]
[[ ! -d "$test_dir/base-app/.agents/skills/setup-firebase" ]]

for backend in supabase firebase convex neon-drizzle; do
  app="$test_dir/app-$backend"
  PATH="$root_dir/tests/fakes:$PATH" \
    "$root_dir/bin/mknext" create --name "$app" --backend "$backend" --yes --quiet
  rg -qx "backend=$backend" "$app/.mknext"
  skill="$app/.agents/skills/setup-$backend/SKILL.md"
  ref="$app/.agents/skills/setup-$backend/REFERENCE.md"
  [[ -f "$skill" && -f "$ref" ]] || {
    printf 'FAIL: missing setup skill files for %s\n' "$backend" >&2
    exit 1
  }
  rg -q "^name: setup-$backend$" "$skill"
  rg -q '^description: .+Use when ' "$skill"
  rg -q 'https://' "$ref"
  node --input-type=module - "$app/package.json" <<'NODE'
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const pkg = JSON.parse(readFileSync(process.argv[2], 'utf8'));
for (const dep of ['@supabase/supabase-js', '@supabase/ssr', 'firebase', 'firebase-admin', 'convex', '@neondatabase/serverless', 'drizzle-orm']) {
  assert.equal(pkg.dependencies?.[dep], undefined, `unexpected deterministic dep ${dep}`);
  assert.equal(pkg.devDependencies?.[dep], undefined, `unexpected deterministic devDep ${dep}`);
}
NODE
done

PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/alias-app" --supabase --yes --quiet
rg -qx 'backend=supabase' "$test_dir/alias-app/.mknext"
[[ -f "$test_dir/alias-app/.agents/skills/setup-supabase/SKILL.md" ]]

(
  cd "$test_dir/base-app"
  cp .mknext "$test_dir/mknext.before"
  dry_add=$(PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" add convex --dry-run)
  rg -q '\.agents/skills/setup-convex/SKILL\.md' <<<"$dry_add"
  cmp -s "$test_dir/mknext.before" .mknext
  [[ ! -e .agents/skills/setup-convex ]]

  outside="$test_dir/outside-skill"
  mkdir -p "$outside"
  ln -s "$outside" .agents/skills/setup-convex
  if PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" add convex --yes --quiet 2>/dev/null; then
    printf 'FAIL: add followed a symlinked backend skill directory\n' >&2
    exit 1
  fi
  [[ ! -e "$outside/SKILL.md" ]]
  rm .agents/skills/setup-convex

  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" add convex --yes --quiet
  rg -qx 'backend=convex' .mknext
  cmp -s "$root_dir/templates/backends/convex/SKILL.md" .agents/skills/setup-convex/SKILL.md
  cmp -s "$root_dir/templates/backends/convex/REFERENCE.md" .agents/skills/setup-convex/REFERENCE.md

  printf 'stale skill\n' >.agents/skills/setup-convex/SKILL.md
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet
  cmp -s "$root_dir/templates/backends/convex/SKILL.md" .agents/skills/setup-convex/SKILL.md

  printf 'ci=local\nmode=autonomous\npreset=b67ek3WsVs\nregion=sin1\naddons=supabase\n' >.mknext
  PATH="$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" sync --quiet
  rg -qx 'backend=supabase' .mknext
  cmp -s "$root_dir/templates/backends/supabase/SKILL.md" .agents/skills/setup-supabase/SKILL.md
)

agent_bin="$test_dir/agent-bin"
agent_log="$test_dir/agent.log"
mkdir -p "$agent_bin"
: >"$agent_log"
for cli in claude codex agy; do
  cat >"$agent_bin/$cli" <<EOF
#!/usr/bin/env bash
printf '%s|%s|%s\n' "$cli" "\$PWD" "\$*" >>"$agent_log"
EOF
  chmod +x "$agent_bin/$cli"
done

PATH="$agent_bin:$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/launch-claude" --backend supabase --agent claude --yes --quiet
PATH="$agent_bin:$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/launch-codex" --backend neon-drizzle --agent codex --yes --quiet
PATH="$agent_bin:$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/launch-agy" --backend firebase --agent agy --yes --quiet

rg -q "^claude\|.*launch-claude\|Read and follow \.agents/skills/setup-supabase/SKILL\.md" "$agent_log"
rg -q "^codex\|.*launch-codex\|Read and follow \.agents/skills/setup-neon-drizzle/SKILL\.md" "$agent_log"
rg -q "^agy\|.*launch-agy\|-i Read and follow \.agents/skills/setup-firebase/SKILL\.md" "$agent_log"

no_agent_bin="$test_dir/no-agent-bin"
mkdir -p "$no_agent_bin"
for cmd in env node bash git sed awk grep find cp mv rm rmdir ls mkdir mktemp dirname basename tr cat chmod cmp head tail wc; do
  if p=$(command -v "$cmd" 2>/dev/null); then
    ln -sf "$p" "$no_agent_bin/$cmd"
  fi
done
missing_out=$(PATH="$root_dir/tests/fakes:$no_agent_bin" \
  "$root_dir/bin/mknext" create --name "$test_dir/missing-agent-app" --backend convex --agent claude --yes --no-color 2>&1)
[[ -f "$test_dir/missing-agent-app/.agents/skills/setup-convex/SKILL.md" ]]
rg -q 'claude is not on PATH' <<<"$missing_out"

: >"$agent_log"
python3 - "$root_dir" "$test_dir" "$agent_bin" <<'PY'
import errno, os, pty, select, subprocess, sys, time
from pathlib import Path

root, test_dir, agent_bin = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
env = dict(os.environ, PATH=f"{agent_bin}:{root}/tests/fakes:{os.environ['PATH']}", MKNEXT_ENABLE_CLAUDE_GUARD='0')
master, slave = pty.openpty()
proc = subprocess.Popen(
    [str(root / 'bin/mknext'), 'create', '--mode', 'guided', '--name', str(test_dir / 'pty-app'), '--no-color'],
    cwd=test_dir, env=env, stdin=slave, stdout=slave, stderr=slave,
)
os.close(slave)
output = ''
answered = set()
deadline = time.monotonic() + 25
try:
    while True:
        if time.monotonic() > deadline:
            raise AssertionError(f'PTY timed out:\n{output}')
        r, _, _ = select.select([master], [], [], 0.1)
        if r:
            try:
                chunk = os.read(master, 65536)
            except OSError as err:
                if err.errno != errno.EIO:
                    raise
                break
            if not chunk:
                break
            output += chunk.decode(errors='replace')
        for prompt, answer in [
            ('shadcn preset code', '\n'),
            ('Vercel deployment region', '\n'),
            ('Choose a backend', '3\n'),
            ('Choose an agent', '3\n'),
            ('Add the current Tailscale', 'n\n'),
            ('Make the first commit', 'n\n'),
        ]:
            if prompt in output and prompt not in answered:
                os.write(master, answer.encode())
                answered.add(prompt)
        if proc.poll() is not None and not r:
            break
    assert proc.wait(timeout=5) == 0, output
finally:
    if proc.poll() is None:
        proc.kill()
        proc.wait()
    os.close(master)
PY
rg -qx 'backend=firebase' "$test_dir/pty-app/.mknext"
rg -q "^agy\|.*pty-app\|-i Read and follow \.agents/skills/setup-firebase/SKILL\.md" "$agent_log"

(
  cd "$test_dir/app-firebase"
  mkdir -p node_modules/.bin "$test_dir/audit-bin"
  ln -sf "$(command -v node)" "$test_dir/audit-bin/node"
  cp "$root_dir/tests/fakes/check-tool" "$test_dir/audit-bin/gitleaks"

  cat >lib/firebase-client.ts <<'TS'
'use client';
export const firebaseConfig = {
  apiKey: process.env.NEXT_PUBLIC_FIREBASE_API_KEY,
  projectId: process.env.NEXT_PUBLIC_FIREBASE_PROJECT_ID,
};
TS
  printf 'NEXT_PUBLIC_FIREBASE_API_KEY=AIzaSyExamplePublicKey\n' >.env.local
  PATH="$test_dir/audit-bin:$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" audit --quiet || {
    printf 'FAIL: audit false-positived on NEXT_PUBLIC_FIREBASE_API_KEY\n' >&2
    exit 1
  }
  rm -f lib/firebase-client.ts .env.local

  for leak in \
    "export const k = process.env.FIREBASE_PRIVATE_KEY;" \
    "export const k = process.env.CONVEX_DEPLOY_KEY;" \
    "import { initializeApp } from 'firebase-admin/app'; void initializeApp;" \
    "import { neon } from '@neondatabase/serverless'; void neon;" \
    "import { fetchQuery } from 'convex/nextjs'; void fetchQuery;"; do
    printf "'use client';\n%s\n" "$leak" >app/leak.tsx
    if PATH="$test_dir/audit-bin:$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" audit --quiet 2>/dev/null; then
      printf 'FAIL: audit missed client leak: %s\n' "$leak" >&2
      exit 1
    fi
    rm -f app/leak.tsx
  done

  git init -q 2>/dev/null || true
  printf '{"type":"service_account"}\n' >serviceAccountKey.json
  git add -f serviceAccountKey.json 2>/dev/null || true
  if PATH="$test_dir/audit-bin:$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" audit --quiet 2>/dev/null; then
    printf 'FAIL: audit accepted tracked serviceAccountKey.json\n' >&2
    exit 1
  fi
  git rm -f --cached serviceAccountKey.json 2>/dev/null || true
  rm -f serviceAccountKey.json

  mkdir -p .convex
  printf 'secret\n' >.convex/state
  git add -f .convex/state 2>/dev/null || true
  if PATH="$test_dir/audit-bin:$root_dir/tests/fakes:$PATH" "$root_dir/bin/mknext" audit --quiet 2>/dev/null; then
    printf 'FAIL: audit accepted tracked .convex/state\n' >&2
    exit 1
  fi
  git rm -f --cached .convex/state 2>/dev/null || true
  rm -rf .convex
)

printf 'PASS: optional agent-based backend setup, agent launch, sync, and security checks pass\n'
