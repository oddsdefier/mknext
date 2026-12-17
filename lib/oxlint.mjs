export function getLintDependencies(env = process.env) {
  return {
    '@cloudflare/oxlint-config': env.CLOUDFLARE_OXLINT_CONFIG_VERSION,
    '@interfere/landmines': env.LANDMINES_VERSION,
    '@oxlint/plugins': env.OXlint_PLUGINS_VERSION,
    oxlint: env.OXlint_VERSION,
    'oxlint-tsgolint': env.OXlint_TSGOLINT_VERSION,
    ultracite: env.ULTRACITE_VERSION,
  };
}

export const lintDependencies = getLintDependencies();

const audit = 'oxlint --type-aware -c oxlint.audit.config.ts';
export const auditScripts = {
  'lint:audit': audit,
  'lint:audit:app': `${audit} --no-error-on-unmatched-pattern --ignore-pattern '**/*.{test,spec,e2e,integration,fixture,test-utils}.*' --ignore-pattern '**/testing/**' --ignore-pattern '**/fixtures/**' --ignore-pattern '**/__tests__/**' --ignore-pattern '**/test/**' --ignore-pattern '**/tests/**' --ignore-pattern 'vitest.*' --ignore-pattern '/*.config.*' --ignore-pattern 'scripts/**' --ignore-pattern 'tools/**'`,
};
