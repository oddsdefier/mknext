export const lintPackages = [
  '@cloudflare/oxlint-config',
  '@interfere/landmines',
  '@oxlint/plugins',
  'oxlint',
  'oxlint-tsgolint',
  'ultracite',
];

export const createProdPackages = [
  'class-variance-authority',
  'cnfast',
  'next',
  'react',
  'react-dom',
  'server-only',
];

export const createDevPackages = [
  ...new Set([
    '@changesets/cli',
    '@tailwindcss/postcss',
    '@testing-library/dom',
    '@testing-library/jest-dom',
    '@testing-library/react',
    '@testing-library/user-event',
    '@types/node',
    '@types/react',
    '@types/react-dom',
    '@vitejs/plugin-react',
    '@vitest/coverage-v8',
    'babel-plugin-react-compiler',
    'husky',
    'jsdom',
    'knip',
    'lint-staged',
    'oxfmt',
    'react-doctor',
    'react-grab',
    'tailwindcss',
    'typescript',
    'vitest',
    ...lintPackages,
  ]),
].sort();

export const legacyReplacedPackages = [
  'clsx',
  'cn',
  'eslint',
  'eslint-config-next',
  'prettier',
  'prettier-plugin-tailwindcss',
  'tailwind-merge',
];

const audit = 'oxlint --type-aware -c oxlint.audit.config.ts';
export const auditScripts = {
  'lint:audit': audit,
  'lint:audit:app': `${audit} --no-error-on-unmatched-pattern --ignore-pattern '**/*.{test,spec,e2e,integration,fixture,test-utils}.*' --ignore-pattern '**/testing/**' --ignore-pattern '**/fixtures/**' --ignore-pattern '**/__tests__/**' --ignore-pattern '**/test/**' --ignore-pattern '**/tests/**' --ignore-pattern 'vitest.*' --ignore-pattern '/*.config.*' --ignore-pattern 'scripts/**' --ignore-pattern 'tools/**'`,
};
