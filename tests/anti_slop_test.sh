#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d "$root_dir/.anti-slop-test.XXXXXX")
trap 'rm -rf "$test_dir"' EXIT
config="$root_dir/templates/oxlint.config.ts"
export PATH="$root_dir/node_modules/.bin:$PATH"

cat >"$test_dir/violations.ts" <<'TS'
import { vi } from 'vitest';

vi.mock('./service');

export const today = new Date().toISOString().slice(0, 10);
export const text = 'The app — a test';
export const cast = source as string;
const enabled = true;
export const options = { ...(enabled ? ({}) : { value: 1 }) };

export function parse(value: (unknown)): string {
  return String(value);
}

export function nested(): void {
  type Result = unknown;
  const read = (): Result => 'value';
  void read;
}

TS

cat >"$test_dir/duplicate.ts" <<'TS'
export const duplicate: object = {};
TS

set +o errexit
output=$(cd "$root_dir" && node_modules/.bin/oxlint --config "$config" "$test_dir/violations.ts" 2>&1)
status=$?
set -o errexit
[[ $status -ne 0 ]] || {
  printf 'FAIL: anti-slop violations passed linting\n' >&2
  exit 1
}
for rule in \
  'landmines-testing(no-test-doubles)' \
  'anti-slop(no-module-mocking)' \
  'quality(no-conditional-empty-object-spread)' \
  'anti-slop(no-unknown-parameters)' \
  'anti-slop(no-utc-today-slice)' \
  'anti-slop(no-ai-prose-tells)' \
  'anti-slop(require-safety-comment-for-type-assertion)' \
  'quality(no-unknown-returns)' \
  'quality(no-known-value-widening)'; do
  grep -Fq "$rule" <<<"$output" || {
    printf 'FAIL: %s behavior was not reported\n%s\n' "$rule" "$output" >&2
    exit 1
  }
done
set +o errexit
duplicate_output=$(cd "$root_dir" && node_modules/.bin/oxlint --config "$config" "$test_dir/duplicate.ts" 2>&1)
duplicate_status=$?
set -o errexit
[[ $duplicate_status -ne 0 ]] || {
  printf 'FAIL: widening expression passed linting\n' >&2
  exit 1
}
count=$(grep -c 'quality(no-known-value-widening)' <<<"$duplicate_output")
[[ $count -eq 1 ]] || {
  printf 'FAIL: widening expression produced %s reports\n' "$count" >&2
  exit 1
}

cat >"$test_dir/alias.ts" <<'TS'
import { vi } from 'vitest';

const mocker = vi;
mocker.mock('./service');
TS

set +o errexit
alias_output=$(cd "$root_dir" && node_modules/.bin/oxlint --config "$config" "$test_dir/alias.ts" 2>&1)
alias_status=$?
set -o errexit
[[ $alias_status -ne 0 ]] || {
  printf 'FAIL: aliased module mocking passed linting\n' >&2
  exit 1
}
grep -Fq 'anti-slop(no-module-mocking)' <<<"$alias_output" || {
  printf 'FAIL: aliased anti-slop(no-module-mocking) behavior was not reported\n%s\n' "$alias_output" >&2
  exit 1
}

cat >"$test_dir/unknown-params.ts" <<'TS'
export function bad(value: unknown) {
  return value;
}

export function badFulfill() {
  return Promise.resolve(1).then((value: unknown) => value);
}

export function badExtra() {
  return Promise.resolve(1).catch((error: unknown, extra: unknown) => [error, extra]);
}
TS

set +o errexit
unknown_output=$(cd "$root_dir" && node_modules/.bin/oxlint --config "$config" "$test_dir/unknown-params.ts" 2>&1)
unknown_status=$?
set -o errexit
[[ $unknown_status -ne 0 ]] || {
  printf 'FAIL: disallowed unknown parameters passed linting\n' >&2
  exit 1
}
unknown_count=$(grep -c 'anti-slop(no-unknown-parameters)' <<<"$unknown_output")
[[ $unknown_count -eq 3 ]] || {
  printf 'FAIL: expected 3 anti-slop(no-unknown-parameters) reports, got %s\n%s\n' "$unknown_count" "$unknown_output" >&2
  exit 1
}

cat >"$test_dir/valid.ts" <<'TS'
declare const source: string;
// WARNING: SAFETY: The consumer accepts text or numbers.
export const value = source as string | number;

export function parse(cause: unknown) {
  return cause instanceof Error ? cause.message : String(cause);
}
TS

(cd "$root_dir" && node_modules/.bin/oxlint --config "$config" "$test_dir/valid.ts")

mkdir -p "$test_dir/typed"
cat >"$test_dir/typed/tsconfig.json" <<'JSON'
{"compilerOptions":{"strict":true,"target":"ES2022","lib":["ES2022"]}}
JSON
cat >"$test_dir/typed/rejection.ts" <<'TS'
function format(cause: unknown) {
  return cause instanceof Error ? cause.message : String(cause);
}

export function handleCatch() {
  return Promise.resolve(1).catch((error: unknown) => format(error));
}

export function handleThen() {
  return Promise.resolve(1).then(
    (value) => value,
    (error: unknown) => format(error),
  );
}
TS

rejection_output=$(cd "$root_dir" && node_modules/.bin/oxlint --type-aware --tsconfig "$test_dir/typed/tsconfig.json" --config "$config" "$test_dir/typed/rejection.ts" 2>&1)
for rule in \
  'anti-slop(no-unknown-parameters)' \
  'unicorn(catch-error-name)' \
  'typescript(use-unknown-in-catch-callback-variable)'; do
  if grep -Fq "$rule" <<<"$rejection_output"; then
    printf 'FAIL: inline rejection handler triggered %s\n%s\n' "$rule" "$rejection_output" >&2
    exit 1
  fi
done

printf 'PASS: anti-slop rules enforce reviewed behavior\n'
