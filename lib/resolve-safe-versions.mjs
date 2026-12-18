import { realpathSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const DEFAULT_REGISTRY = 'https://registry.npmjs.org';
const DEFAULT_TIMEOUT_MS = 5000;
const MINUTE_MS = 60_000;
const EXACT_SEMVER_RE = /^\d+\.\d+\.\d+$/;
const SAFE_VAR_RE = /^[A-Za-z_][A-Za-z0-9_]*$/;

const DEFAULT_POLICY = {
  minimumReleaseAge: 4320,
  minimumReleaseAgeStrict: true,
  trustPolicy: 'no-downgrade',
  trustPolicyIgnoreAfter: 43200,
};

const NEVER_RESOLVE = new Set([
  'MKNEXT_SOURCE_REPOSITORY',
  'NODE_MIN_VERSION',
  'PNPM_VERSION',
  'SOCKET_CLI_VERSION',
]);

const PACKAGE_SPECS = {
  CHANGESETS_VERSION: { pkg: '@changesets/cli', range: '^' },
  CLOUDFLARE_OXLINT_CONFIG_VERSION: { pkg: '@cloudflare/oxlint-config', range: '~' },
  CNFAST_VERSION: { pkg: 'cnfast', range: '~' },
  CVA_VERSION: { pkg: 'class-variance-authority', range: '~' },
  HUSKY_VERSION: { pkg: 'husky', range: '^' },
  JSDOM_VERSION: { pkg: 'jsdom', range: '^' },
  KNIP_VERSION: { pkg: 'knip', range: '^' },
  LANDMINES_VERSION: { pkg: '@interfere/landmines', range: '~' },
  LINT_STAGED_VERSION: { pkg: 'lint-staged', range: '^' },
  NEXT_VERSION: { pkg: 'next', range: '^' },
  OXFMT_VERSION: { pkg: 'oxfmt', range: '~' },
  OXlint_PLUGINS_VERSION: { pkg: '@oxlint/plugins', range: '^' },
  OXlint_TSGOLINT_VERSION: { pkg: 'oxlint-tsgolint', range: '^' },
  OXlint_VERSION: { pkg: 'oxlint', range: '^' },
  REACT_COMPILER_VERSION: { pkg: 'babel-plugin-react-compiler', range: '^' },
  REACT_DOCTOR_VERSION: { pkg: 'react-doctor', range: '~' },
  REACT_DOM_VERSION: { pkg: 'react-dom', range: '^' },
  REACT_GRAB_VERSION: { pkg: 'react-grab', range: '~' },
  REACT_VERSION: { pkg: 'react', range: '^' },
  SERVER_ONLY_VERSION: { pkg: 'server-only', range: '~' },
  SHADCN_VERSION: { pkg: 'shadcn', range: '^' },
  SUPABASE_CLI_VERSION: { pkg: 'supabase', range: '^' },
  SUPABASE_JS_VERSION: { pkg: '@supabase/supabase-js', range: '^' },
  SUPABASE_SSR_VERSION: { pkg: '@supabase/ssr', range: '~' },
  TAILWIND_POSTCSS_VERSION: { pkg: '@tailwindcss/postcss', range: '^' },
  TAILWIND_VERSION: { pkg: 'tailwindcss', range: '^' },
  TESTING_LIBRARY_DOM_VERSION: { pkg: '@testing-library/dom', range: '^' },
  TESTING_LIBRARY_JEST_DOM_VERSION: { pkg: '@testing-library/jest-dom', range: '^' },
  TESTING_LIBRARY_REACT_VERSION: { pkg: '@testing-library/react', range: '^' },
  TESTING_LIBRARY_USER_EVENT_VERSION: { pkg: '@testing-library/user-event', range: '^' },
  TYPESCRIPT_VERSION: { pkg: 'typescript', range: '^' },
  TYPES_NODE_VERSION: { pkg: '@types/node', range: '^' },
  TYPES_REACT_DOM_VERSION: { pkg: '@types/react-dom', range: '^' },
  TYPES_REACT_VERSION: { pkg: '@types/react', range: '^' },
  // Hold Ultracite on ~8.3.x so upstream minor releases cannot silently enable breaking rules.
  ULTRACITE_VERSION: { pkg: 'ultracite', range: '~' },
  VITEST_COVERAGE_V8_VERSION: { pkg: '@vitest/coverage-v8', range: '^' },
  VITEST_VERSION: { pkg: 'vitest', range: '^' },
  VITE_REACT_VERSION: { pkg: '@vitejs/plugin-react', range: '^' },
  ZOD_VERSION: { pkg: 'zod', range: '^' },
};

const LOCKSTEP_GROUPS = [
  ['REACT_VERSION', 'REACT_DOM_VERSION'],
  ['TAILWIND_VERSION', 'TAILWIND_POSTCSS_VERSION'],
  ['OXlint_VERSION', 'OXlint_PLUGINS_VERSION'],
  ['VITEST_VERSION', 'VITEST_COVERAGE_V8_VERSION'],
];

function assertSafeVar(varName) {
  if (typeof varName !== 'string' || !SAFE_VAR_RE.test(varName)) {
    throw new Error(`Invalid version variable name: ${String(varName)}`);
  }
}

function assertExactSemver(varName, value) {
  if (typeof value !== 'string' || !EXACT_SEMVER_RE.test(value)) {
    throw new Error(`Invalid exact semver for ${varName}: ${String(value)}`);
  }
  return value;
}

function parseSemver(version) {
  if (typeof version !== 'string' || !EXACT_SEMVER_RE.test(version)) return null;
  return version.split('.').map(Number);
}

function compareSemver(a, b) {
  if (a[0] !== b[0]) return a[0] - b[0];
  if (a[1] !== b[1]) return a[1] - b[1];
  return a[2] - b[2];
}

function getCeiling([major, minor, patch], range) {
  if (range === '~') return [major, minor + 1, 0];
  if (major > 0) return [major + 1, 0, 0];
  if (minor > 0) return [0, minor + 1, 0];
  return [0, 0, patch + 1];
}

function parsePartialSemver(raw) {
  const cleaned = raw.trim().replace(/^v/i, '');
  if (!cleaned || cleaned === '*' || cleaned === 'x' || cleaned === 'X') {
    return { parts: [0, 0, 0], wildcards: 3 };
  }
  const tokens = cleaned.split('.');
  if (tokens.length > 3) return null;
  const parts = [];
  let wildcards = 0;
  for (const token of tokens) {
    if (token === '*' || token === 'x' || token === 'X') {
      parts.push(0);
      wildcards += 1;
    } else if (/^\d+$/.test(token)) {
      if (wildcards > 0) return null;
      parts.push(Number(token));
    } else {
      return null;
    }
  }
  while (parts.length < 3) {
    parts.push(0);
    wildcards += 1;
  }
  return { parts, wildcards };
}

function matchesComparator(versionParts, comparator) {
  const token = comparator.trim();
  if (!token || token === '*' || token === 'x' || token === 'X') return true;
  const match = /^(>=|<=|>|<|=|\^|~)?\s*(.+)$/.exec(token);
  if (!match) return null;
  const op = match[1] ?? '=';
  const parsed = parsePartialSemver(match[2]);
  if (!parsed) return null;
  const { parts, wildcards } = parsed;
  if (wildcards === 3) return true;
  if (op === '>=') return compareSemver(versionParts, parts) >= 0;
  if (op === '>') {
    if (wildcards === 2) return compareSemver(versionParts, [parts[0] + 1, 0, 0]) >= 0;
    if (wildcards === 1) return compareSemver(versionParts, [parts[0], parts[1] + 1, 0]) >= 0;
    return compareSemver(versionParts, parts) > 0;
  }
  if (op === '<=') {
    if (wildcards === 2) return compareSemver(versionParts, [parts[0] + 1, 0, 0]) < 0;
    if (wildcards === 1) return compareSemver(versionParts, [parts[0], parts[1] + 1, 0]) < 0;
    return compareSemver(versionParts, parts) <= 0;
  }
  if (op === '<') return compareSemver(versionParts, parts) < 0;
  if (op === '^') {
    const upper =
      wildcards === 2
        ? [parts[0] + 1, 0, 0]
        : parts[0] > 0
          ? [parts[0] + 1, 0, 0]
          : wildcards === 1 || parts[1] > 0
            ? [0, parts[1] + 1, 0]
            : [0, 0, parts[2] + 1];
    return compareSemver(versionParts, parts) >= 0 && compareSemver(versionParts, upper) < 0;
  }
  if (op === '~') {
    const upper = wildcards === 2 ? [parts[0] + 1, 0, 0] : [parts[0], parts[1] + 1, 0];
    return compareSemver(versionParts, parts) >= 0 && compareSemver(versionParts, upper) < 0;
  }
  if (wildcards === 2) {
    return (
      compareSemver(versionParts, parts) >= 0 &&
      compareSemver(versionParts, [parts[0] + 1, 0, 0]) < 0
    );
  }
  if (wildcards === 1) {
    return (
      compareSemver(versionParts, parts) >= 0 &&
      compareSemver(versionParts, [parts[0], parts[1] + 1, 0]) < 0
    );
  }
  return compareSemver(versionParts, parts) === 0;
}

export function satisfiesSemverRange(version, rangeExpr) {
  if (typeof rangeExpr !== 'string') return true;
  const trimmed = rangeExpr.trim();
  if (!trimmed || trimmed === '*' || trimmed === 'latest') return true;
  const versionParts = parseSemver(version);
  if (!versionParts) return false;

  const branches = trimmed.split(/\s*\|\|\s*/);
  let recognizedAny = false;
  for (const branch of branches) {
    const expr = branch.trim();
    if (!expr) continue;
    const hyphenMatch = /^(\S+)\s+-\s+(\S+)$/.exec(expr);
    if (hyphenMatch) {
      const low = matchesComparator(versionParts, `>=${hyphenMatch[1]}`);
      const high = matchesComparator(versionParts, `<=${hyphenMatch[2]}`);
      if (low === null || high === null) continue;
      recognizedAny = true;
      if (low && high) return true;
      continue;
    }
    const tokens = expr
      .replace(/([<>]=?|=|\^|~)\s+/g, '$1')
      .split(/\s+/)
      .filter(Boolean);
    if (tokens.length === 0) continue;
    let branchValid = true;
    let branchMatch = true;
    for (const token of tokens) {
      const result = matchesComparator(versionParts, token);
      if (result === null) {
        branchValid = false;
        break;
      }
      if (!result) branchMatch = false;
    }
    if (!branchValid) continue;
    recognizedAny = true;
    if (branchMatch) return true;
  }
  return !recognizedAny;
}

function stripYamlComment(line) {
  let quote = null;
  for (let i = 0; i < line.length; i += 1) {
    const ch = line[i];
    if (quote) {
      if (ch === '\\' && quote === '"') i += 1;
      else if (ch === quote) quote = null;
    } else if (ch === "'" || ch === '"') {
      quote = ch;
    } else if (ch === '#' && (i === 0 || /\s/.test(line[i - 1]))) {
      return line.slice(0, i);
    }
  }
  return line;
}

function unquoteYaml(value) {
  const trimmed = value.trim();
  if (
    trimmed.length >= 2 &&
    ((trimmed.startsWith("'") && trimmed.endsWith("'")) ||
      (trimmed.startsWith('"') && trimmed.endsWith('"')))
  ) {
    return trimmed.slice(1, -1).trim();
  }
  return trimmed;
}

async function readWorkspacePolicy(workspacePath) {
  const policy = { ...DEFAULT_POLICY, minimumReleaseAgeExclude: new Set() };
  if (!workspacePath) return policy;
  let content;
  try {
    content = await readFile(workspacePath, 'utf8');
  } catch {
    return policy;
  }
  let inExcludeList = false;
  for (const rawLine of content.replace(/\r\n?/g, '\n').split('\n')) {
    const line = stripYamlComment(rawLine).trimEnd();
    if (!line.trim()) continue;
    if (inExcludeList) {
      const item = /^\s*-\s+(.+)$/.exec(line);
      if (item) {
        const entry = unquoteYaml(item[1]);
        if (entry) policy.minimumReleaseAgeExclude.add(entry);
        continue;
      }
      inExcludeList = false;
      if (!/^\S/.test(line)) continue;
    }
    const match = /^([A-Za-z0-9_-]+):\s*(.*)$/.exec(line);
    if (!match) continue;
    const [, key, rawValue] = match;
    const trimmed = rawValue.trim();
    if (key === 'minimumReleaseAge') {
      const raw = unquoteYaml(trimmed);
      if (raw !== '') {
        const minutes = Number(raw);
        if (Number.isFinite(minutes) && minutes >= 0) policy.minimumReleaseAge = minutes;
      }
    } else if (key === 'minimumReleaseAgeStrict') {
      const flag = unquoteYaml(trimmed);
      if (flag === 'true' || flag === 'false') policy.minimumReleaseAgeStrict = flag === 'true';
    } else if (key === 'trustPolicy') {
      const value = unquoteYaml(trimmed);
      if (value) policy.trustPolicy = value;
    } else if (key === 'trustPolicyIgnoreAfter') {
      const raw = unquoteYaml(trimmed);
      if (raw !== '') {
        const minutes = Number(raw);
        if (Number.isFinite(minutes)) policy.trustPolicyIgnoreAfter = minutes;
      }
    } else if (key === 'minimumReleaseAgeExclude') {
      if (!trimmed) {
        inExcludeList = true;
      } else if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
        for (const part of trimmed.slice(1, -1).split(',')) {
          const entry = unquoteYaml(part);
          if (entry) policy.minimumReleaseAgeExclude.add(entry);
        }
      }
    }
  }
  return policy;
}

async function readExistingVersions(existingPackagePath) {
  const existing = new Map();
  if (!existingPackagePath) return existing;
  let data;
  try {
    data = JSON.parse(await readFile(existingPackagePath, 'utf8'));
  } catch {
    return existing;
  }
  for (const group of ['optionalDependencies', 'devDependencies', 'dependencies']) {
    const entries = data?.[group];
    if (!entries || typeof entries !== 'object') continue;
    for (const [pkg, version] of Object.entries(entries)) {
      if (typeof version === 'string' && EXACT_SEMVER_RE.test(version)) {
        existing.set(pkg, version);
      }
    }
  }
  return existing;
}

function getTrustLevel(meta) {
  if (meta?._npmUser?.trustedPublisher) return 2;
  if (meta?.dist?.attestations) return 1;
  return 0;
}

function filterEligibleVersions({ pkg, floor, range, existingVersion, packument, policy, nowMs }) {
  const versions = packument?.versions;
  if (!versions || typeof versions !== 'object' || Array.isArray(versions)) {
    throw new Error('packument missing versions');
  }
  const time = packument.time && typeof packument.time === 'object' ? packument.time : {};
  const latest = parseSemver(packument['dist-tags']?.latest);
  const floorParts = parseSemver(floor);
  const ceilingParts = getCeiling(floorParts, range);
  let minParts = floorParts;
  if (existingVersion) {
    const existingParts = parseSemver(existingVersion);
    if (
      existingParts &&
      compareSemver(existingParts, floorParts) >= 0 &&
      compareSemver(existingParts, ceilingParts) < 0
    ) {
      minParts = existingParts;
    }
  }

  let earliestTrust2 = Number.POSITIVE_INFINITY;
  let earliestTrust1 = Number.POSITIVE_INFINITY;
  if (policy.trustPolicy === 'no-downgrade') {
    for (const [version, meta] of Object.entries(versions)) {
      if (version === 'created' || version === 'modified') continue;
      if (!Object.hasOwn(time, version) || typeof time[version] !== 'string') continue;
      const publishedMs = Date.parse(time[version]);
      if (!Number.isFinite(publishedMs)) continue;
      const trust = getTrustLevel(meta);
      if (trust === 2 && publishedMs < earliestTrust2) earliestTrust2 = publishedMs;
      else if (trust === 1 && publishedMs < earliestTrust1) earliestTrust1 = publishedMs;
    }
  }

  const minAgeMs = policy.minimumReleaseAge * MINUTE_MS;
  const ignoreAfterMs = policy.trustPolicyIgnoreAfter * MINUTE_MS;
  const eligible = new Set();

  for (const [version, meta] of Object.entries(versions)) {
    const parts = parseSemver(version);
    if (!parts) continue;
    if (compareSemver(parts, minParts) < 0 || compareSemver(parts, ceilingParts) >= 0) continue;
    if (latest && compareSemver(parts, latest) > 0) continue;
    if (meta?.deprecated) continue;

    const rawTime = Object.hasOwn(time, version) ? time[version] : undefined;
    const publishedMs = typeof rawTime === 'string' ? Date.parse(rawTime) : Number.NaN;
    const excluded =
      policy.minimumReleaseAgeExclude.has(pkg) ||
      policy.minimumReleaseAgeExclude.has(`${pkg}@${version}`);
    if (policy.minimumReleaseAge > 0 && !excluded) {
      if (!Number.isFinite(publishedMs) || nowMs - publishedMs < minAgeMs) continue;
    }

    if (policy.trustPolicy === 'no-downgrade') {
      if (!Number.isFinite(publishedMs)) continue;
      const checkTrust =
        policy.trustPolicyIgnoreAfter <= 0 || nowMs - publishedMs <= ignoreAfterMs;
      if (checkTrust) {
        const maxOlderTrust =
          earliestTrust2 < publishedMs ? 2 : earliestTrust1 < publishedMs ? 1 : 0;
        if (getTrustLevel(meta) < maxOlderTrust) continue;
      }
    }

    eligible.add(version);
  }
  return eligible;
}

function pickHighest(versions) {
  let best = null;
  let bestParts = null;
  for (const version of versions) {
    const parts = parseSemver(version);
    if (!parts) continue;
    if (!bestParts || compareSemver(parts, bestParts) > 0) {
      best = version;
      bestParts = parts;
    }
  }
  return best;
}

function warnFallback(varName, floor, reason) {
  process.stderr.write(`mknext: keeping ${varName}@${floor} (${reason})\n`);
}

function warnPreserved(varName, existingVersion, floor) {
  process.stderr.write(
    `mknext: preserving ${varName}@${existingVersion} (above safe range floor ${floor})\n`,
  );
}

function sortDescending(versions) {
  return [...versions].sort((a, b) => compareSemver(parseSemver(b), parseSemver(a)));
}

function getPeerDependencies(fetchedEntry, version) {
  const peers = fetchedEntry?.packument?.versions?.[version]?.peerDependencies;
  if (!peers || typeof peers !== 'object' || Array.isArray(peers)) return null;
  return peers;
}

function isPairPeerCompatible(varA, verA, varB, verB, fetched) {
  const pkgA = PACKAGE_SPECS[varA].pkg;
  const pkgB = PACKAGE_SPECS[varB].pkg;
  const peersA = getPeerDependencies(fetched.get(varA), verA);
  if (peersA && Object.hasOwn(peersA, pkgB) && !satisfiesSemverRange(verB, peersA[pkgB])) {
    return false;
  }
  const peersB = getPeerDependencies(fetched.get(varB), verB);
  if (peersB && Object.hasOwn(peersB, pkgA) && !satisfiesSemverRange(verA, peersB[pkgA])) {
    return false;
  }
  return true;
}

function reconcilePeerDependencies({ result, toResolve, fetched, floors, preservedVars }) {
  const lockstepByVar = new Map();
  for (const group of LOCKSTEP_GROUPS) {
    const members = group.filter((varName) => fetched.has(varName));
    if (members.length < 2) continue;
    for (const member of members) lockstepByVar.set(member, members);
  }

  const candidateList = (varName) => {
    if (preservedVars.has(varName)) return [result[varName]];
    const members = lockstepByVar.get(varName);
    if (members) {
      const [first, ...rest] = members;
      const shared = [...fetched.get(first).eligible].filter((v) =>
        rest.every((m) => fetched.get(m).eligible.has(v)),
      );
      return sortDescending(shared);
    }
    return sortDescending(fetched.get(varName).eligible);
  };

  const assignVersion = (varName, version) => {
    const members = lockstepByVar.get(varName);
    if (members) {
      for (const member of members) result[member] = assertExactSemver(member, version);
    } else {
      result[varName] = assertExactSemver(varName, version);
    }
  };

  for (let pass = 0; pass < toResolve.length; pass += 1) {
    let changed = false;
    for (let i = 0; i < toResolve.length; i += 1) {
      const varA = toResolve[i];
      if (!fetched.get(varA)?.ok) continue;
      for (let j = i + 1; j < toResolve.length; j += 1) {
        const varB = toResolve[j];
        if (!fetched.get(varB)?.ok) continue;
        if (isPairPeerCompatible(varA, result[varA], varB, result[varB], fetched)) continue;

        const candsA = candidateList(varA);
        const candsB = candidateList(varB);
        let best = null;
        for (const verA of candsA) {
          for (const verB of candsB) {
            if (isPairPeerCompatible(varA, verA, varB, verB, fetched)) {
              best = [verA, verB];
              break;
            }
          }
          if (best) break;
        }
        if (best) {
          if (result[varA] !== best[0] || result[varB] !== best[1]) {
            assignVersion(varA, best[0]);
            assignVersion(varB, best[1]);
            changed = true;
          }
        } else {
          const reason = `incompatible peerDependencies between ${PACKAGE_SPECS[varA].pkg} and ${PACKAGE_SPECS[varB].pkg}`;
          let pairChanged = false;
          if (!preservedVars.has(varA) && result[varA] !== floors.get(varA)) {
            assignVersion(varA, floors.get(varA));
            warnFallback(varA, floors.get(varA), reason);
            pairChanged = true;
          }
          if (!preservedVars.has(varB) && result[varB] !== floors.get(varB)) {
            assignVersion(varB, floors.get(varB));
            warnFallback(varB, floors.get(varB), reason);
            pairChanged = true;
          }
          if (pairChanged) changed = true;
        }
      }
    }
    if (!changed) break;
  }
}

async function fetchPackument(registry, pkg, fetchImpl, timeoutMs) {
  const url = `${registry}/${encodeURIComponent(pkg)}`;
  const response = await fetchImpl(url, {
    headers: { accept: 'application/json' },
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

export async function resolveSafeVersions({
  vars,
  env = process.env,
  workspacePath,
  existingPackagePath,
  nowMs = Date.now(),
  fetchImpl = globalThis.fetch,
  timeoutMs = DEFAULT_TIMEOUT_MS,
}) {
  if (!Array.isArray(vars) || vars.length === 0) {
    throw new Error('At least one version variable is required');
  }

  const floors = new Map();
  const toResolve = [];
  for (const varName of new Set(vars)) {
    assertSafeVar(varName);
    if (NEVER_RESOLVE.has(varName)) {
      floors.set(varName, assertExactSemver(varName, env[varName]));
      continue;
    }
    if (!Object.hasOwn(PACKAGE_SPECS, varName)) {
      throw new Error(`Unknown version variable: ${varName}`);
    }
    floors.set(varName, assertExactSemver(varName, env[varName]));
    toResolve.push(varName);
  }

  const result = Object.fromEntries(floors);
  if (env.MKNEXT_PINNED === '1' || env.npm_config_offline === 'true' || toResolve.length === 0) {
    return result;
  }

  const [policy, existing] = await Promise.all([
    readWorkspacePolicy(workspacePath),
    readExistingVersions(existingPackagePath),
  ]);
  const registry = (env.npm_config_registry || DEFAULT_REGISTRY).replace(/\/+$/, '');

  const preservedVars = new Set();
  const fetched = new Map(
    await Promise.all(
      toResolve.map(async (varName) => {
        const { pkg, range } = PACKAGE_SPECS[varName];
        const floor = floors.get(varName);
        const existingVersion = existing.get(pkg);
        const existingParts = existingVersion ? parseSemver(existingVersion) : null;
        const ceilingParts = getCeiling(parseSemver(floor), range);
        const aboveCeiling = Boolean(
          existingParts && compareSemver(existingParts, ceilingParts) >= 0,
        );
        try {
          const packument = await fetchPackument(registry, pkg, fetchImpl, timeoutMs);
          const eligible = filterEligibleVersions({
            pkg,
            floor,
            range,
            existingVersion,
            packument,
            policy,
            nowMs,
          });
          return [varName, { ok: true, eligible, packument, existingVersion, aboveCeiling }];
        } catch (error) {
          const reason = error instanceof Error ? error.message : String(error);
          return [varName, { ok: false, reason, existingVersion, aboveCeiling }];
        }
      }),
    ),
  );

  const handled = new Set();
  for (const group of LOCKSTEP_GROUPS) {
    const members = group.filter((varName) => fetched.has(varName));
    if (members.length < 2) continue;
    for (const varName of members) handled.add(varName);

    const firstExisting = fetched.get(members[0]).existingVersion;
    if (
      firstExisting &&
      members.every(
        (varName) =>
          fetched.get(varName).aboveCeiling && fetched.get(varName).existingVersion === firstExisting,
      )
    ) {
      for (const varName of members) {
        result[varName] = assertExactSemver(varName, firstExisting);
        preservedVars.add(varName);
        warnPreserved(varName, firstExisting, floors.get(varName));
      }
      continue;
    }

    const failure = members.find((varName) => !fetched.get(varName).ok);
    if (failure) {
      const { reason } = fetched.get(failure);
      for (const varName of members) {
        warnFallback(varName, floors.get(varName), `${PACKAGE_SPECS[failure].pkg}: ${reason}`);
      }
      continue;
    }

    const [first, ...rest] = members;
    const shared = [...fetched.get(first).eligible].filter((version) =>
      rest.every((member) => fetched.get(member).eligible.has(version)),
    );
    const chosen = pickHighest(shared);
    if (!chosen) {
      for (const varName of members) {
        warnFallback(varName, floors.get(varName), 'no shared eligible version');
      }
      continue;
    }
    for (const varName of members) result[varName] = assertExactSemver(varName, chosen);
  }

  for (const varName of toResolve) {
    if (handled.has(varName)) continue;
    const entry = fetched.get(varName);
    if (entry.aboveCeiling && entry.existingVersion) {
      result[varName] = assertExactSemver(varName, entry.existingVersion);
      preservedVars.add(varName);
      warnPreserved(varName, entry.existingVersion, floors.get(varName));
      continue;
    }
    if (!entry.ok) {
      warnFallback(varName, floors.get(varName), entry.reason);
      continue;
    }
    const chosen = pickHighest(entry.eligible);
    if (!chosen) {
      warnFallback(varName, floors.get(varName), 'no eligible version');
      continue;
    }
    result[varName] = assertExactSemver(varName, chosen);
  }

  reconcilePeerDependencies({ result, toResolve, fetched, floors, preservedVars });

  return result;
}

function parseCliArgs(argv) {
  let workspacePath;
  let existingPackagePath;
  let format = 'shell';
  const vars = [];
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--workspace') {
      if (i + 1 >= argv.length) throw new Error('--workspace requires a path');
      i += 1;
      workspacePath = argv[i];
    } else if (arg === '--existing-package') {
      if (i + 1 >= argv.length) throw new Error('--existing-package requires a path');
      i += 1;
      existingPackagePath = argv[i];
    } else if (arg === '--format') {
      if (i + 1 >= argv.length) throw new Error('--format requires shell or json');
      i += 1;
      format = argv[i];
      if (format !== 'shell' && format !== 'json') {
        throw new Error(`Unsupported format: ${format}`);
      }
    } else if (arg.startsWith('-')) {
      throw new Error(`Unknown option: ${arg}`);
    } else {
      vars.push(arg);
    }
  }
  return { workspacePath, existingPackagePath, format, vars };
}

function isMainModule() {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(fileURLToPath(import.meta.url)) === realpathSync(process.argv[1]);
  } catch {
    return false;
  }
}

if (isMainModule()) {
  try {
    const options = parseCliArgs(process.argv.slice(2));
    const resolved = await resolveSafeVersions(options);
    if (options.format === 'json') {
      process.stdout.write(`${JSON.stringify(resolved, null, 2)}\n`);
    } else {
      for (const [varName, version] of Object.entries(resolved)) {
        assertSafeVar(varName);
        assertExactSemver(varName, version);
        process.stdout.write(`export ${varName}='${version}'\n`);
      }
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`mknext: ${message}\n`);
    process.exitCode = 1;
  }
}
