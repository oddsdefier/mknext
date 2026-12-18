#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root_dir"

source versions.env
[[ "$OXlint_VERSION" == "$OXlint_PLUGINS_VERSION" ]]
node --input-type=module - "$OXlint_VERSION" "$OXlint_TSGOLINT_VERSION" "$CLOUDFLARE_OXLINT_CONFIG_VERSION" "$LANDMINES_VERSION" "$ULTRACITE_VERSION" <<'NODE'
import assert from "node:assert/strict";
import pkg from "./package.json" with { type: "json" };
const [oxlint, tsgolint, cloudflare, landmines, ultracite] = process.argv.slice(2);
assert.equal(pkg.devDependencies.oxlint, oxlint);
assert.equal(pkg.devDependencies["@oxlint/plugins"], oxlint);
assert.equal(pkg.devDependencies["oxlint-tsgolint"], tsgolint);
assert.equal(pkg.devDependencies["@cloudflare/oxlint-config"], cloudflare);
assert.equal(pkg.devDependencies["@interfere/landmines"], landmines);
assert.equal(pkg.devDependencies.ultracite, ultracite);
NODE

# install.sh and update.sh clone the newest release tag. A hardcoded commit or
# checksum would go stale, because no release step writes one.
if grep -qE 'MKNEXT_RELEASE_REF|MKNEXT_SOURCE_SHA256' install.sh versions.env lib/commands/update.sh; then
  printf 'FAIL: a hardcoded release commit or checksum came back\n' >&2
  exit 1
fi

# These files ship to generated projects and stay in use here. Keep one copy.
shared_files=(
  .agents/skills/mknext/SKILL.md
  docs/mknext.md
  scripts/git-hooks/config.sh
  scripts/git-hooks/lib.sh
  scripts/git-hooks/commit-msg.sh
  scripts/git-hooks/pre-push.sh
  .husky/commit-msg
  .husky/pre-push
  .github/pull_request_template.md
  .github/workflows/pr-governance.yml
  .github/workflows/strip-ai-pr-body.yml
)
for file in "${shared_files[@]}"; do
  cmp -s "templates/$file" "$file" || {
    printf 'FAIL: templates/%s and %s are different\n' "$file" "$file" >&2
    exit 1
  }
done

node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const guide = readFileSync('docs/mknext.md', 'utf-8');
const skill = readFileSync('.agents/skills/mknext/SKILL.md', 'utf-8');
const match = /^---\n[\s\S]*?\n---\n\n([\s\S]*)$/.exec(skill);
assert.ok(match, 'SKILL.md is missing valid YAML frontmatter');
assert.equal(match[1], guide, 'SKILL.md body drifted from docs/mknext.md');
NODE

rg -q '^  macos:$' .github/workflows/ci.yml || {
  printf 'FAIL: repository CI does not test macOS\n' >&2
  exit 1
}
rg -q 'bash tests/real_scaffold_smoke.sh' .github/workflows/ci.yml || {
  printf 'FAIL: repository CI lacks a real scaffold smoke test\n' >&2
  exit 1
}
[[ -f tests/real_scaffold_smoke.sh ]] || {
  printf 'FAIL: real scaffold smoke test is missing\n' >&2
  exit 1
}

if command -v shellcheck >/dev/null 2>&1; then
  mapfile -t scripts < <(git ls-files '*.sh' bin/mknext)
  shellcheck --severity=warning --external-sources "${scripts[@]}" || {
    printf 'FAIL: shellcheck reported problems\n' >&2
    exit 1
  }
else
  printf 'SKIP: shellcheck is not installed\n'
fi

printf 'PASS: repository pins, shared files, and shell scripts are consistent\n'
