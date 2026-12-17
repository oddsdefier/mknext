export const lintDependencies = {
  '@cloudflare/oxlint-config': process.env.CLOUDFLARE_OXLINT_CONFIG_VERSION,
  '@interfere/landmines': process.env.LANDMINES_VERSION,
  '@oxlint/plugins': process.env.OXlint_PLUGINS_VERSION,
  oxlint: process.env.OXlint_VERSION,
  'oxlint-tsgolint': process.env.OXlint_TSGOLINT_VERSION,
  ultracite: process.env.ULTRACITE_VERSION,
};

const audit = 'oxlint --type-aware -c oxlint.audit.config.ts';
export const auditScripts = {
  'lint:audit': audit,
  'lint:audit:app': `${audit} --no-error-on-unmatched-pattern --ignore-pattern '**/*.{test,spec,e2e,integration,fixture,test-utils}.*' --ignore-pattern '**/testing/**' --ignore-pattern '**/fixtures/**' --ignore-pattern '**/__tests__/**' --ignore-pattern '**/test/**' --ignore-pattern '**/tests/**' --ignore-pattern 'vitest.*' --ignore-pattern '/*.config.*' --ignore-pattern 'scripts/**' --ignore-pattern 'tools/**'`,
};
