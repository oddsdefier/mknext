#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

chmod +x "$root_dir/tests/fakes/corepack" "$root_dir/tests/fakes/pnpm"
check_log="$test_dir/checks.log"
: >"$check_log"

MKNEXT_CHECK_LOG="$check_log" \
  MKNEXT_EXPECT_PACKAGE_MANAGER=pnpm@12.29.0 \
  MKNEXT_FAKE_PNPM_VERSION=12.29.0 \
  PATH="$root_dir/tests/fakes:$PATH" \
  "$root_dir/bin/mknext" create --name "$test_dir/app" --yes --quiet

rg -q '^pnpm dlx shadcn@latest init --preset b67ek3WsVs --template next --name app\.mknext\.[A-Za-z0-9]+ --yes$' "$check_log"
rg -q '^preset=b67ek3WsVs$' "$test_dir/app/.mknext"
rg -q '^minimumReleaseAge: 4320$' "$test_dir/app/pnpm-workspace.yaml"
rg -q '^minimumReleaseAgeStrict: true$' "$test_dir/app/pnpm-workspace.yaml"
rg -q '^trustPolicy: no-downgrade$' "$test_dir/app/pnpm-workspace.yaml"
rg -q '"packageManager": "pnpm@12\.29\.0"' "$test_dir/app/package.json"

printf 'PASS: create applies active pnpm version and workspace policy before install\n'
