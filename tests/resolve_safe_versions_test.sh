#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

unset MKNEXT_PINNED npm_config_offline
chmod +x "$root_dir/tests/fakes/pnpm" "$root_dir/tests/fakes/corepack"

# Verify versions.env vars stay aligned with MKNEXT_CREATE_VERSION_VARS.
env_vars=$(awk -F= '/^[A-Za-z_][A-Za-z0-9_]*=/{print $1}' "$root_dir/versions.env" | sort)
mapped_vars=$(
  ROOT_DIR="$root_dir"
  source "$root_dir/lib/config.sh"
  printf '%s\n' \
    MKNEXT_SOURCE_REPOSITORY \
    NODE_MIN_VERSION \
    PNPM_VERSION \
    SOCKET_CLI_VERSION \
    "${MKNEXT_CREATE_VERSION_VARS[@]}" \
    "${MKNEXT_SUPABASE_VERSION_VARS[@]}" | sort
)
if [[ "$env_vars" != "$mapped_vars" ]]; then
  printf 'FAIL: versions.env does not match MKNEXT_CREATE_VERSION_VARS\n' >&2
  exit 1
fi

node --input-type=module - "$root_dir" "$test_dir" <<'NODE'
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdir, readFile, readdir, symlink, writeFile } from 'node:fs/promises';
import http from 'node:http';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const [rootDir, testDir] = process.argv.slice(2);
const resolverPath = path.join(rootDir, 'lib/resolve-safe-versions.mjs');
const { resolveSafeVersions } = await import(pathToFileURL(resolverPath).href);

const now = Date.now();
const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const isoAgo = (ms) => new Date(now - ms).toISOString();

const tp = () => ({
  _npmUser: { name: 'bot', trustedPublisher: { id: 'github', oidcConfigId: 'oidc:test' } },
  dist: { attestations: { url: 'https://registry.npmjs.org/-/npm/v1/attestations/test' } },
});
const att = () => ({
  _npmUser: { name: 'maintainer' },
  dist: { attestations: { url: 'https://registry.npmjs.org/-/npm/v1/attestations/test' } },
});
const plain = () => ({ _npmUser: { name: 'maintainer' }, dist: {} });

function makePackument(latest, entries) {
  const versions = {};
  const time = {
    created: isoAgo(400 * DAY),
    modified: isoAgo(HOUR),
  };
  for (const [version, spec] of Object.entries(entries)) {
    versions[version] = { name: 'pkg', version, ...(spec.meta ?? plain()) };
    if (spec.deprecated) versions[version].deprecated = spec.deprecated;
    if (spec.time !== undefined) time[version] = spec.time;
  }
  return { 'dist-tags': { latest }, versions, time };
}

let routes = new Map();
let requests = [];
const activeTimers = new Set();

const server = http.createServer((req, res) => {
  requests.push({ url: req.url, accept: req.headers.accept ?? '' });
  const pkg = decodeURIComponent((req.url ?? '').slice(1));
  const handler = routes.get(pkg);
  if (!handler) {
    res.writeHead(404, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: 'Not found' }));
    return;
  }
  if (typeof handler === 'function') {
    handler(req, res);
    return;
  }
  res.writeHead(200, { 'content-type': 'application/json' });
  res.end(JSON.stringify(handler));
});

await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const { port } = server.address();
const registry = `http://127.0.0.1:${port}/`;

function runAsync(command, args, options) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { ...options, stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = '';
    let stderr = '';
    child.stdout.setEncoding('utf8');
    child.stderr.setEncoding('utf8');
    child.stdout.on('data', (chunk) => {
      stdout += chunk;
    });
    child.stderr.on('data', (chunk) => {
      stderr += chunk;
    });
    child.on('error', reject);
    child.on('close', (status) => resolve({ status, stdout, stderr }));
  });
}

function runCli(args, env) {
  return runAsync(process.execPath, [resolverPath, ...args], { env });
}

function runMknext(args, { cwd, env }) {
  return runAsync(path.join(rootDir, 'bin/mknext'), args, { cwd, env });
}

try {
  const baseEnv = { npm_config_registry: registry };

  // 1. Pinned and offline fast-paths make zero HTTP calls and ignore existingPackagePath.
  const existingPkg = path.join(testDir, 'existing.json');
  await writeFile(
    existingPkg,
    JSON.stringify({ devDependencies: { knip: '6.58.0' } }),
  );
  requests = [];
  const pinned = await resolveSafeVersions({
    vars: ['KNIP_VERSION', 'PNPM_VERSION', 'NODE_MIN_VERSION', 'SOCKET_CLI_VERSION'],
    env: {
      ...baseEnv,
      MKNEXT_PINNED: '1',
      KNIP_VERSION: '6.56.0',
      PNPM_VERSION: '12.29.0',
      NODE_MIN_VERSION: '22.22.2',
      SOCKET_CLI_VERSION: '1.23.0',
    },
    existingPackagePath: existingPkg,
    nowMs: now,
  });
  assert.deepEqual(pinned, {
    KNIP_VERSION: '6.56.0',
    PNPM_VERSION: '12.29.0',
    NODE_MIN_VERSION: '22.22.2',
    SOCKET_CLI_VERSION: '1.23.0',
  });
  assert.equal(requests.length, 0);

  const offline = await resolveSafeVersions({
    vars: ['KNIP_VERSION'],
    env: { ...baseEnv, npm_config_offline: 'true', KNIP_VERSION: '6.56.0' },
    existingPackagePath: existingPkg,
    nowMs: now,
  });
  assert.deepEqual(offline, { KNIP_VERSION: '6.56.0' });
  assert.equal(requests.length, 0);

  // 2. Never-resolved vars make zero HTTP calls even when online.
  const neverResolved = await resolveSafeVersions({
    vars: ['PNPM_VERSION', 'NODE_MIN_VERSION', 'SOCKET_CLI_VERSION'],
    env: {
      ...baseEnv,
      PNPM_VERSION: '12.29.0',
      NODE_MIN_VERSION: '22.22.2',
      SOCKET_CLI_VERSION: '1.23.0',
    },
    nowMs: now,
  });
  assert.equal(neverResolved.PNPM_VERSION, '12.29.0');
  assert.equal(requests.length, 0);

  // 3. Range bounds (^, ^0.x, ^0.0.x, ~), prereleases, dist-tags.latest, deprecated, Accept header.
  routes = new Map([
    [
      'knip',
      makePackument('6.58.0', {
        '6.56.0': { time: isoAgo(10 * DAY), meta: tp() },
        '6.57.0-beta.1': { time: isoAgo(9 * DAY), meta: tp() },
        '6.57.0': { time: isoAgo(8 * DAY), meta: tp() },
        '6.58.0': { time: isoAgo(6 * DAY), meta: tp(), deprecated: 'broken' },
        '6.59.0': { time: isoAgo(5 * DAY), meta: tp() }, // above latest
        '7.0.0': { time: isoAgo(5 * DAY), meta: tp() }, // above caret major
      }),
    ],
    [
      'ultracite',
      makePackument('8.4.0', {
        '8.3.2': { time: isoAgo(10 * DAY), meta: tp() },
        '8.3.5': { time: isoAgo(5 * DAY), meta: tp() },
        '8.4.0': { time: isoAgo(5 * DAY), meta: tp() }, // above tilde minor
      }),
    ],
    [
      '@cloudflare/oxlint-config',
      makePackument('0.3.0', {
        '0.2.0': { time: isoAgo(10 * DAY), meta: tp() },
        '0.2.4': { time: isoAgo(5 * DAY), meta: tp() },
        '0.3.0': { time: isoAgo(5 * DAY), meta: tp() }, // above tilde minor
      }),
    ],
    [
      'shadcn',
      makePackument('0.2.0', {
        '0.1.0': { time: isoAgo(10 * DAY), meta: tp() },
        '0.1.3': { time: isoAgo(5 * DAY), meta: tp() },
        '0.2.0': { time: isoAgo(5 * DAY), meta: tp() }, // above ^0.1 ceiling
      }),
    ],
    [
      'jsdom',
      makePackument('0.0.2', {
        '0.0.1': { time: isoAgo(10 * DAY), meta: tp() },
        '0.0.2': { time: isoAgo(5 * DAY), meta: tp() }, // above ^0.0.1 ceiling
      }),
    ],
  ]);

  requests = [];
  const ranged = await resolveSafeVersions({
    vars: [
      'KNIP_VERSION',
      'ULTRACITE_VERSION',
      'CLOUDFLARE_OXLINT_CONFIG_VERSION',
      'SHADCN_VERSION',
      'JSDOM_VERSION',
    ],
    env: {
      ...baseEnv,
      KNIP_VERSION: '6.56.0',
      ULTRACITE_VERSION: '8.3.2',
      CLOUDFLARE_OXLINT_CONFIG_VERSION: '0.2.0',
      SHADCN_VERSION: '0.1.0',
      JSDOM_VERSION: '0.0.1',
    },
    nowMs: now,
  });
  assert.deepEqual(ranged, {
    KNIP_VERSION: '6.57.0',
    ULTRACITE_VERSION: '8.3.5',
    CLOUDFLARE_OXLINT_CONFIG_VERSION: '0.2.4',
    SHADCN_VERSION: '0.1.3',
    JSDOM_VERSION: '0.0.1',
  });
  assert.ok(requests.length === 5);
  assert.ok(requests.every((r) => r.accept === 'application/json'));
  assert.ok(requests.some((r) => r.url === '/%40cloudflare%2Foxlint-config'));

  // 3b. Numeric semver comparison (1.10.0 > 1.9.0, not lexicographic).
  routes = new Map([
    [
      'knip',
      makePackument('1.10.0', {
        '1.9.0': { time: isoAgo(10 * DAY), meta: tp() },
        '1.10.0': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
  ]);
  const numeric = await resolveSafeVersions({
    vars: ['KNIP_VERSION'],
    env: { ...baseEnv, KNIP_VERSION: '1.9.0' },
    nowMs: now,
  });
  assert.deepEqual(numeric, { KNIP_VERSION: '1.10.0' });

  // 4. --existing-package raises minimum inside [floor, ceiling) and preserves exact versions above ceiling.
  const existingCases = path.join(testDir, 'existing-cases.json');
  await writeFile(
    existingCases,
    JSON.stringify({
      devDependencies: {
        knip: '6.58.0', // exact in range; immature 6.58.0 excludes 6.57.0 and falls back to floor 6.56.0
        husky: '^9.2.0', // floating -> ignored (still picks mature 9.1.9)
        vitest: '6.0.0', // exact above ceiling -> preserved (never silently downgraded by sync)
      },
    }),
  );
  routes = new Map([
    [
      'knip',
      makePackument('6.58.0', {
        '6.56.0': { time: isoAgo(10 * DAY), meta: tp() },
        '6.57.0': { time: isoAgo(6 * DAY), meta: tp() },
        '6.58.0': { time: isoAgo(2 * HOUR), meta: tp() }, // immature
      }),
    ],
    [
      'husky',
      makePackument('9.2.0', {
        '9.1.7': { time: isoAgo(10 * DAY), meta: att() },
        '9.1.9': { time: isoAgo(5 * DAY), meta: att() },
        '9.2.0': { time: isoAgo(2 * HOUR), meta: att() },
      }),
    ],
    [
      'vitest',
      makePackument('6.0.0', {
        '5.1.2': { time: isoAgo(10 * DAY), meta: tp() },
        '5.2.0': { time: isoAgo(5 * DAY), meta: tp() },
        '6.0.0': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
  ]);
  const withoutExisting = await resolveSafeVersions({
    vars: ['KNIP_VERSION'],
    env: { ...baseEnv, KNIP_VERSION: '6.56.0' },
    nowMs: now,
  });
  assert.deepEqual(withoutExisting, { KNIP_VERSION: '6.57.0' });
  const keptExisting = await resolveSafeVersions({
    vars: ['KNIP_VERSION', 'HUSKY_VERSION', 'VITEST_VERSION'],
    env: { ...baseEnv, KNIP_VERSION: '6.56.0', HUSKY_VERSION: '9.1.7', VITEST_VERSION: '5.1.2' },
    existingPackagePath: existingCases,
    nowMs: now,
  });
  assert.deepEqual(keptExisting, {
    KNIP_VERSION: '6.56.0',
    HUSKY_VERSION: '9.1.9',
    VITEST_VERSION: '6.0.0',
  });

  // 4b. peerDependencies compatibility picks highest mutually compatible pair.
  routes = new Map([
    [
      'oxlint',
      makePackument('1.98.0', {
        '1.97.0': { time: isoAgo(10 * DAY), meta: tp() },
        '1.98.0': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      'oxlint-tsgolint',
      makePackument('7.0.2015', {
        '7.0.2009': { time: isoAgo(10 * DAY), meta: { ...tp(), peerDependencies: { oxlint: '>=1.97.0' } } },
        '7.0.2010': { time: isoAgo(6 * DAY), meta: { ...tp(), peerDependencies: { oxlint: '>=1.98.0' } } },
        '7.0.2015': { time: isoAgo(5 * DAY), meta: { ...tp(), peerDependencies: { oxlint: '>=1.99.0' } } },
      }),
    ],
    [
      'vitest',
      makePackument('5.2.0', {
        '5.1.2': { time: isoAgo(10 * DAY), meta: tp() },
        '5.2.0': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      '@vitest/coverage-v8',
      makePackument('5.2.0', {
        '5.1.2': { time: isoAgo(10 * DAY), meta: tp() },
        '5.2.0': { time: isoAgo(1 * HOUR), meta: tp() }, // immature -> lockstep holds both at 5.1.2
      }),
    ],
  ]);
  const peerChecked = await resolveSafeVersions({
    vars: ['OXlint_VERSION', 'OXlint_TSGOLINT_VERSION', 'VITEST_VERSION', 'VITEST_COVERAGE_V8_VERSION'],
    env: {
      ...baseEnv,
      OXlint_VERSION: '1.97.0',
      OXlint_TSGOLINT_VERSION: '7.0.2009',
      VITEST_VERSION: '5.1.2',
      VITEST_COVERAGE_V8_VERSION: '5.1.2',
    },
    nowMs: now,
  });
  assert.deepEqual(peerChecked, {
    OXlint_VERSION: '1.98.0',
    OXlint_TSGOLINT_VERSION: '7.0.2010',
    VITEST_VERSION: '5.1.2',
    VITEST_COVERAGE_V8_VERSION: '5.1.2',
  });

  // 5. Release age & YAML exclude parsing (even with minimumReleaseAgeStrict: false).
  const workspaceYaml = path.join(testDir, 'pnpm-workspace.yaml');
  await writeFile(
    workspaceYaml,
    [
      'minimumReleaseAge: 4320 # 3 days',
      'minimumReleaseAgeStrict: false',
      'minimumReleaseAgeExclude:',
      '  - next@16.5.2 # security fix',
      "  - '@changesets/cli@3.2.5'",
      '  - "cnfast"',
      'trustPolicy: no-downgrade',
      'trustPolicyIgnoreAfter: 43200',
    ].join('\n') + '\n',
  );
  routes = new Map([
    [
      'next',
      makePackument('16.5.3', {
        '16.5.2': { time: isoAgo(10 * HOUR), meta: tp() }, // excluded
        '16.5.3': { time: isoAgo(2 * HOUR), meta: tp() }, // immature, not excluded
      }),
    ],
    [
      '@changesets/cli',
      makePackument('3.2.6', {
        '3.2.0': { time: isoAgo(10 * DAY), meta: tp() },
        '3.2.5': { time: isoAgo(5 * HOUR), meta: tp() }, // excluded
        '3.2.6': { time: isoAgo(1 * HOUR), meta: tp() }, // immature
      }),
    ],
    [
      'cnfast',
      makePackument('0.2.3', {
        '0.2.0': { time: isoAgo(10 * DAY), meta: tp() },
        '0.2.3': { time: isoAgo(1 * HOUR), meta: tp() }, // unversioned exclude
      }),
    ],
    [
      'knip',
      makePackument('6.57.0', {
        '6.56.0': { time: isoAgo(10 * DAY), meta: tp() },
        '6.57.0': { time: isoAgo(71 * HOUR), meta: tp() }, // < 72h rejected even if strict=false
      }),
    ],
  ]);
  const aged = await resolveSafeVersions({
    vars: ['NEXT_VERSION', 'CHANGESETS_VERSION', 'CNFAST_VERSION', 'KNIP_VERSION'],
    env: {
      ...baseEnv,
      NEXT_VERSION: '16.5.2',
      CHANGESETS_VERSION: '3.2.0',
      CNFAST_VERSION: '0.2.0',
      KNIP_VERSION: '6.56.0',
    },
    workspacePath: workspaceYaml,
    nowMs: now,
  });
  assert.deepEqual(aged, {
    NEXT_VERSION: '16.5.2',
    CHANGESETS_VERSION: '3.2.5',
    CNFAST_VERSION: '0.2.3',
    KNIP_VERSION: '6.56.0',
  });

  // 5b. Blank YAML numerics keep defaults (never fail open to 0), explicit 0 works,
  // and indented non-list keys exit minimumReleaseAgeExclude.
  routes = new Map([
    [
      'knip',
      makePackument('6.57.0', {
        '6.56.0': { time: isoAgo(10 * DAY), meta: tp() },
        '6.57.0': { time: isoAgo(2 * HOUR), meta: tp() }, // immature
      }),
    ],
    [
      'husky',
      makePackument('9.1.8', {
        '9.1.7': { time: isoAgo(45 * DAY), meta: att() },
        '9.1.8': { time: isoAgo(35 * DAY), meta: plain() }, // allowed under default 30d window
      }),
    ],
  ]);
  for (const [label, body] of [
    ['blank', 'minimumReleaseAge:\ntrustPolicyIgnoreAfter:\n'],
    ['comment', 'minimumReleaseAge: # blank\ntrustPolicyIgnoreAfter: # blank\n'],
    ['single-quoted-empty', "minimumReleaseAge: ''\ntrustPolicyIgnoreAfter: ''\n"],
    ['double-quoted-empty', 'minimumReleaseAge: ""\ntrustPolicyIgnoreAfter: ""\n'],
    [
      'nested-key',
      'minimumReleaseAge: 4320\nminimumReleaseAgeExclude:\n  nested:\n    - knip@6.57.0\n',
    ],
  ]) {
    const ws = path.join(testDir, `ws-${label}.yaml`);
    await writeFile(ws, body);
    const out = await resolveSafeVersions({
      vars: ['KNIP_VERSION', 'HUSKY_VERSION'],
      env: { ...baseEnv, KNIP_VERSION: '6.56.0', HUSKY_VERSION: '9.1.7' },
      workspacePath: ws,
      nowMs: now,
    });
    assert.deepEqual(out, { KNIP_VERSION: '6.56.0', HUSKY_VERSION: '9.1.8' }, label);
  }
  const zeroAgeWs = path.join(testDir, 'ws-zero-age.yaml');
  await writeFile(zeroAgeWs, 'minimumReleaseAge: 0\n');
  const zeroAge = await resolveSafeVersions({
    vars: ['KNIP_VERSION'],
    env: { ...baseEnv, KNIP_VERSION: '6.56.0' },
    workspacePath: zeroAgeWs,
    nowMs: now,
  });
  assert.deepEqual(zeroAge, { KNIP_VERSION: '6.57.0' });

  // 6. Trust policy: 2 > 1 > 0, trustPolicyIgnoreAfter window, and <= 0 always-enforce.
  routes = new Map([
    [
      'knip',
      makePackument('6.56.4', {
        '6.56.0': { time: isoAgo(20 * DAY), meta: tp() },
        '6.56.1': { time: isoAgo(10 * DAY), meta: att() }, // 2 -> 1 rejected
        '6.56.2': { time: isoAgo(5 * DAY), meta: plain() }, // 2 -> 0 rejected
        '6.56.3': { time: isoAgo(4 * DAY), meta: tp() }, // 2 -> 2 ok
        '6.56.4': { time: isoAgo(40 * HOUR), meta: tp() }, // immature
      }),
    ],
    [
      'husky',
      makePackument('9.1.9', {
        '9.1.7': { time: isoAgo(45 * DAY), meta: att() },
        '9.1.8': { time: isoAgo(35 * DAY), meta: plain() }, // > 30d ignoreAfter -> allowed
        '9.1.9': { time: isoAgo(5 * DAY), meta: plain() }, // within 30d, 1 -> 0 rejected
      }),
    ],
  ]);
  const trusted = await resolveSafeVersions({
    vars: ['KNIP_VERSION', 'HUSKY_VERSION'],
    env: { ...baseEnv, KNIP_VERSION: '6.56.0', HUSKY_VERSION: '9.1.7' },
    nowMs: now,
  });
  assert.deepEqual(trusted, { KNIP_VERSION: '6.56.3', HUSKY_VERSION: '9.1.8' });

  const strictTrustWs = path.join(testDir, 'strict-trust.yaml');
  await writeFile(strictTrustWs, 'trustPolicy: no-downgrade\ntrustPolicyIgnoreAfter: 0\n');
  const alwaysTrusted = await resolveSafeVersions({
    vars: ['HUSKY_VERSION'],
    env: { ...baseEnv, HUSKY_VERSION: '9.1.7' },
    workspacePath: strictTrustWs,
    nowMs: now,
  });
  assert.deepEqual(alwaysTrusted, { HUSKY_VERSION: '9.1.7' });

  const offTrustWs = path.join(testDir, 'off-trust.yaml');
  await writeFile(offTrustWs, 'trustPolicy: off\n');
  const untrusted = await resolveSafeVersions({
    vars: ['HUSKY_VERSION'],
    env: { ...baseEnv, HUSKY_VERSION: '9.1.7' },
    workspacePath: offTrustWs,
    nowMs: now,
  });
  assert.deepEqual(untrusted, { HUSKY_VERSION: '9.1.9' });

  // 7. Lockstep groups: intersection on publish skew, whole-group fallback on fetch failure.
  routes = new Map([
    [
      'oxlint',
      makePackument('1.98.0', {
        '1.97.0': { time: isoAgo(10 * DAY), meta: tp() },
        '1.98.0': { time: isoAgo(73 * HOUR), meta: tp() },
      }),
    ],
    [
      '@oxlint/plugins',
      makePackument('1.98.0', {
        '1.97.0': { time: isoAgo(10 * DAY), meta: tp() },
        '1.98.0': { time: isoAgo(71 * HOUR), meta: tp() }, // skewed < 72h
      }),
    ],
    [
      'react',
      makePackument('19.3.2', {
        '19.3.1': { time: isoAgo(10 * DAY), meta: tp() },
        '19.3.2': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      'react-dom',
      makePackument('19.3.2', {
        '19.3.1': { time: isoAgo(10 * DAY), meta: tp() },
        '19.3.2': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      'tailwindcss',
      makePackument('4.3.6', {
        '4.3.5': { time: isoAgo(10 * DAY), meta: tp() },
        '4.3.6': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      '@tailwindcss/postcss',
      (_req, res) => {
        res.writeHead(500);
        res.end('boom');
      },
    ],
  ]);
  const lockstep = await resolveSafeVersions({
    vars: [
      'OXlint_VERSION',
      'OXlint_PLUGINS_VERSION',
      'REACT_VERSION',
      'REACT_DOM_VERSION',
      'TAILWIND_VERSION',
      'TAILWIND_POSTCSS_VERSION',
    ],
    env: {
      ...baseEnv,
      OXlint_VERSION: '1.97.0',
      OXlint_PLUGINS_VERSION: '1.97.0',
      REACT_VERSION: '19.3.1',
      REACT_DOM_VERSION: '19.3.1',
      TAILWIND_VERSION: '4.3.5',
      TAILWIND_POSTCSS_VERSION: '4.3.5',
    },
    nowMs: now,
  });
  assert.deepEqual(lockstep, {
    OXlint_VERSION: '1.97.0',
    OXlint_PLUGINS_VERSION: '1.97.0',
    REACT_VERSION: '19.3.2',
    REACT_DOM_VERSION: '19.3.2',
    TAILWIND_VERSION: '4.3.5',
    TAILWIND_POSTCSS_VERSION: '4.3.5',
  });

  // 8. Non-2xx, invalid JSON, timeout, and empty eligible set warn and fall back to floor.
  routes = new Map([
    [
      'knip',
      (_req, res) => {
        res.writeHead(200, { 'content-type': 'application/json' });
        res.end('{not json');
      },
    ],
    [
      'husky',
      (_req, res) => {
        const timer = setTimeout(() => {
          activeTimers.delete(timer);
          if (!res.writableEnded) {
            res.writeHead(200);
            res.end('{}');
          }
        }, 1000);
        activeTimers.add(timer);
      },
    ],
    [
      'vitest',
      makePackument('5.1.2', {
        '5.1.2': { time: isoAgo(1 * HOUR), meta: tp() }, // immature floor, no exclude
      }),
    ],
  ]);
  const stderrChunks = [];
  const origWrite = process.stderr.write.bind(process.stderr);
  process.stderr.write = (chunk) => {
    stderrChunks.push(String(chunk));
    return true;
  };
  let fallback;
  try {
    fallback = await resolveSafeVersions({
      vars: ['KNIP_VERSION', 'HUSKY_VERSION', 'VITEST_VERSION', 'JSDOM_VERSION'],
      env: {
        ...baseEnv,
        KNIP_VERSION: '6.56.0',
        HUSKY_VERSION: '9.1.7',
        VITEST_VERSION: '5.1.2',
        JSDOM_VERSION: '31.3.0', // 404
      },
      nowMs: now,
      timeoutMs: 100,
    });
  } finally {
    process.stderr.write = origWrite;
  }
  assert.deepEqual(fallback, {
    KNIP_VERSION: '6.56.0',
    HUSKY_VERSION: '9.1.7',
    VITEST_VERSION: '5.1.2',
    JSDOM_VERSION: '31.3.0',
  });
  const warnings = stderrChunks.join('');
  assert.match(warnings, /keeping KNIP_VERSION@6\.56\.0/);
  assert.match(warnings, /keeping HUSKY_VERSION@9\.1\.7/);
  assert.match(warnings, /keeping VITEST_VERSION@5\.1\.2/);
  assert.match(warnings, /keeping JSDOM_VERSION@31\.3\.0/);

  // 9. CLI shell/json output & security validation.
  routes = new Map([
    [
      'knip',
      makePackument('6.57.1', {
        '6.56.0': { time: isoAgo(10 * DAY), meta: tp() },
        '6.57.1': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
  ]);
  const shellRun = await runCli(['--format', 'shell', 'KNIP_VERSION'], {
    ...process.env,
    npm_config_registry: registry,
    KNIP_VERSION: '6.56.0',
  });
  assert.equal(shellRun.status, 0, shellRun.stderr);
  assert.match(shellRun.stdout.trim(), /^export KNIP_VERSION='6\.57\.1'$/);

  const jsonRun = await runCli(['--format', 'json', 'KNIP_VERSION'], {
    ...process.env,
    npm_config_registry: registry,
    KNIP_VERSION: '6.56.0',
  });
  assert.equal(jsonRun.status, 0, jsonRun.stderr);
  assert.deepEqual(JSON.parse(jsonRun.stdout), { KNIP_VERSION: '6.57.1' });

  const resolverLink = path.join(testDir, 'resolver-link.mjs');
  await symlink(resolverPath, resolverLink);
  const symlinkRun = await runAsync(
    process.execPath,
    ['--preserve-symlinks-main', resolverLink, '--format', 'shell', 'KNIP_VERSION'],
    { env: { ...process.env, npm_config_registry: registry, KNIP_VERSION: '6.56.0' } },
  );
  assert.equal(symlinkRun.status, 0, symlinkRun.stderr);
  assert.match(symlinkRun.stdout.trim(), /^export KNIP_VERSION='6\.57\.1'$/);

  const emptyRoot = path.join(testDir, 'empty-resolver-root');
  await mkdir(path.join(emptyRoot, 'lib'), { recursive: true });
  await writeFile(path.join(emptyRoot, 'lib/resolve-safe-versions.mjs'), 'process.exit(0);\n');
  const emptyShell = await runAsync(
    'bash',
    [
      '-c',
      'set -euo pipefail; ROOT_DIR="$1"; source "$2/lib/log.sh"; source "$2/lib/config.sh"; load_resolved_versions KNIP_VERSION',
      '--',
      emptyRoot,
      rootDir,
    ],
    { env: { ...process.env, KNIP_VERSION: '6.56.0' } },
  );
  assert.notEqual(emptyShell.status, 0);
  assert.match(emptyShell.stderr, /no version exports/);

  for (const [args, extraEnv] of [
    [['KNIP_VERSION'], { KNIP_VERSION: "6.56.0'; echo pwned #" }],
    [['BAD;NAME'], { 'BAD;NAME': '1.0.0' }],
    [['UNKNOWN_VERSION'], { UNKNOWN_VERSION: '1.0.0' }],
    [['MKNEXT_SOURCE_REPOSITORY'], { MKNEXT_SOURCE_REPOSITORY: 'https://example.com/repo.git' }],
  ]) {
    const bad = await runCli(args, { ...process.env, npm_config_registry: registry, ...extraEnv });
    assert.notEqual(bad.status, 0, `expected failure for ${args.join(' ')}`);
    assert.equal(bad.stdout, '');
  }

  // 10. End-to-end create, sync, migrate (plus dry-run makes 0 HTTP requests).
  routes = new Map([
    [
      'shadcn',
      makePackument('4.25.0', {
        '4.24.1': { time: isoAgo(10 * DAY), meta: tp() },
        '4.25.0': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      'knip',
      makePackument('6.57.2', {
        '6.56.0': { time: isoAgo(10 * DAY), meta: tp() },
        '6.57.2': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      'oxlint',
      makePackument('1.98.0', {
        '1.97.0': { time: isoAgo(10 * DAY), meta: tp() },
        '1.98.0': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      '@oxlint/plugins',
      makePackument('1.98.0', {
        '1.97.0': { time: isoAgo(10 * DAY), meta: tp() },
        '1.98.0': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
    [
      'cnfast',
      makePackument('0.2.2', {
        '0.2.0': { time: isoAgo(10 * DAY), meta: tp() },
        '0.2.2': { time: isoAgo(5 * DAY), meta: tp() },
      }),
    ],
  ]);

  const homeDir = path.join(testDir, 'home');
  await mkdir(homeDir, { recursive: true });
  const checkLog = path.join(testDir, 'e2e.log');
  await writeFile(checkLog, '');
  const e2eEnv = {
    ...process.env,
    HOME: homeDir,
    PATH: `${path.join(rootDir, 'tests/fakes')}:${process.env.PATH}`,
    npm_config_registry: registry,
    MKNEXT_CHECK_LOG: checkLog,
    MKNEXT_ENABLE_CLAUDE_GUARD: '0',
    MKNEXT_FAKE_SHADCN_VERSION: '4.25.0',
    MKNEXT_FAKE_CREATE_LOCK: '1',
  };
  delete e2eEnv.MKNEXT_PINNED;
  delete e2eEnv.npm_config_offline;

  const appDir = path.join(testDir, 'resolved-app');
  requests = [];
  const createDry = await runMknext(['create', '--name', appDir, '--dry-run', '--quiet'], {
    cwd: testDir,
    env: e2eEnv,
  });
  assert.equal(createDry.status, 0, createDry.stderr);
  assert.equal(requests.length, 0);

  requests = [];
  const createRes = await runMknext(['create', '--name', appDir, '--yes', '--quiet'], {
    cwd: testDir,
    env: e2eEnv,
  });
  assert.equal(createRes.status, 0, createRes.stderr);
  assert.ok(requests.length > 0);

  const createdPkg = JSON.parse(await readFile(path.join(appDir, 'package.json'), 'utf8'));
  const createdKnip = JSON.parse(await readFile(path.join(appDir, 'knip.json'), 'utf8'));
  const logText = await readFile(checkLog, 'utf8');
  assert.match(logText, /^pnpm dlx shadcn@4\.25\.0 init /m);
  assert.match(logText, /^pnpm dlx shadcn@4\.25\.0 eject --yes$/m);
  assert.match(logText, /^pnpm install --lockfile-only --ignore-scripts$/m);
  assert.equal(createdPkg.devDependencies.knip, '6.57.2');
  assert.equal(createdPkg.devDependencies.oxlint, '1.98.0');
  assert.equal(createdPkg.devDependencies['@oxlint/plugins'], '1.98.0');
  assert.equal(createdPkg.dependencies.cnfast, '0.2.2');
  assert.equal(createdKnip.$schema, 'https://unpkg.com/knip@6.57.2/schema.json');

  // sync --dry-run makes 0 HTTP requests; sync bumps knip and keeps existing newer husky.
  routes.set(
    'knip',
    makePackument('6.57.3', {
      '6.56.0': { time: isoAgo(10 * DAY), meta: tp() },
      '6.57.3': { time: isoAgo(5 * DAY), meta: tp() },
    }),
  );
  routes.set(
    'husky',
    makePackument('9.2.0', {
      '9.1.7': { time: isoAgo(10 * DAY), meta: att() },
      '9.2.0': { time: isoAgo(5 * DAY), meta: att() },
    }),
  );
  createdPkg.devDependencies.husky = '9.2.0';
  await writeFile(path.join(appDir, 'package.json'), `${JSON.stringify(createdPkg, null, 2)}\n`);

  requests = [];
  const syncDry = await runMknext(['sync', '--dry-run', '--quiet'], { cwd: appDir, env: e2eEnv });
  assert.equal(syncDry.status, 0, syncDry.stderr);
  assert.equal(requests.length, 0);

  const syncRes = await runMknext(['sync', '--quiet'], { cwd: appDir, env: e2eEnv });
  assert.equal(syncRes.status, 0, syncRes.stderr);
  const syncedPkg = JSON.parse(await readFile(path.join(appDir, 'package.json'), 'utf8'));
  const syncedKnip = JSON.parse(await readFile(path.join(appDir, 'knip.json'), 'utf8'));
  assert.equal(syncedPkg.devDependencies.knip, '6.57.3');
  assert.equal(syncedPkg.devDependencies.husky, '9.2.0');
  assert.equal(syncedKnip.$schema, 'https://unpkg.com/knip@6.57.3/schema.json');

  // migrate --dry-run makes 0 HTTP requests; migrate resolves & stays idempotent on rerun.
  const migrateDir = path.join(testDir, 'migrate-app');
  await mkdir(path.join(migrateDir, 'lib'), { recursive: true });
  await writeFile(
    path.join(migrateDir, 'package.json'),
    JSON.stringify({
      name: 'legacy',
      private: true,
      dependencies: { clsx: '2.1.1', 'tailwind-merge': '3.6.0' },
      devDependencies: { eslint: '9.0.0' },
    }),
  );
  await writeFile(path.join(migrateDir, 'eslint.config.mjs'), 'export default [];\n');
  await writeFile(
    path.join(migrateDir, 'lib/utils.ts'),
    "import { clsx, type ClassValue } from 'clsx';\nimport { twMerge } from 'tailwind-merge';\nexport function cn(...inputs: ClassValue[]) { return twMerge(clsx(inputs)); }\n",
  );
  await writeFile(path.join(migrateDir, 'pnpm-workspace.yaml'), 'minimumReleaseAge: 4320\n');

  requests = [];
  const migDry = await runMknext(['migrate', '--dry-run', '--quiet'], { cwd: migrateDir, env: e2eEnv });
  assert.equal(migDry.status, 0, migDry.stderr);
  assert.equal(requests.length, 0);

  const migRes = await runMknext(['migrate', '--yes', '--quiet'], { cwd: migrateDir, env: e2eEnv });
  assert.equal(migRes.status, 0, migRes.stderr);
  const migPkg = JSON.parse(await readFile(path.join(migrateDir, 'package.json'), 'utf8'));
  assert.equal(migPkg.devDependencies.oxlint, '1.98.0');
  assert.equal(migPkg.devDependencies['@oxlint/plugins'], '1.98.0');
  assert.equal(migPkg.dependencies.cnfast, '0.2.2');

  const backupsBefore = await readdir(path.join(migrateDir, '.mknext-migrate-backups'));
  await writeFile(checkLog, '');
  const migAgain = await runMknext(['migrate', '--quiet'], { cwd: migrateDir, env: e2eEnv });
  assert.equal(migAgain.status, 0, migAgain.stderr);
  assert.match(migAgain.stdout, /already migrated/);
  const backupsAfter = await readdir(path.join(migrateDir, '.mknext-migrate-backups'));
  assert.equal(backupsAfter.length, backupsBefore.length);
  assert.equal(await readFile(checkLog, 'utf8'), '');
} finally {
  for (const timer of activeTimers) clearTimeout(timer);
  server.closeAllConnections?.();
  await new Promise((resolve) => server.close(resolve));
}
NODE

printf 'PASS: safe version resolver enforces policy, lockstep, security, and CLI wiring\n'
