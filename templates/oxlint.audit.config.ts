import { defineConfig } from 'oxlint';
import type { OxlintConfig } from 'oxlint';
import vitest from 'ultracite/oxlint/vitest';

import baseConfig from './oxlint.config.ts';

const findTestFiles = () => {
  for (const override of baseConfig.overrides) {
    if (Object.hasOwn(override.rules, 'anti-slop/no-ai-prose-tells')) {
      return override.files;
    }
  }
  throw new Error('Expected test override in oxlint.config.ts.');
};
const TEST_FILES = findTestFiles();
const VITEST_OVERRIDE_FILES = vitest.overrides[0]?.files;
if (VITEST_OVERRIDE_FILES === undefined) {
  throw new Error('Expected Vitest override in ultracite/oxlint/vitest.');
}

const NEXT_ROUTE_DEFAULT_EXPORT_FILES = [
  '{app,src/app}/**/{page,layout,loading,error,global-error,not-found,global-not-found,template,default,manifest,robots,sitemap,icon,apple-icon,opengraph-image,twitter-image,forbidden,unauthorized}.{js,jsx,ts,tsx}',
  './proxy.{js,ts}',
  'src/proxy.{js,ts}',
];

const OBSOLETE_STACK_RULES = {
  'react/forbid-component-props': 'off',
  'react/forward-ref-uses-ref': 'off',
  'react/jsx-filename-extension': 'off',
  'react/jsx-no-literals': 'off',
} satisfies OxlintConfig['rules'];

const BASE_ERROR_AND_FORMATTER_CONFLICTS = {
  'import/exports-last': 'off',
  'import/extensions': 'off',
  'import/group-exports': 'off',
  'import/named': 'off',
  'sort-imports': 'off',
  'sort-keys': 'off',
  'sort-vars': 'off',
  'typescript/explicit-function-return-type': 'off',
  'typescript/explicit-module-boundary-types': 'off',
  'typescript/prefer-readonly-parameter-types': 'off',
  'unicorn/number-literal-case': 'off',
  'vitest/require-test-timeout': 'off',
} satisfies OxlintConfig['rules'];

const ES5_AND_CONFLICTING_STYLE_RULES = {
  'init-declarations': 'off',
  'no-continue': 'off',
  'no-ternary': 'off',
  'no-underscore-dangle': 'off',
  'no-undefined': 'off',
  'oxc/no-async-await': 'off',
  'oxc/no-optional-chaining': 'off',
  'oxc/no-rest-spread-properties': 'off',
  'unicorn/no-null': 'off',
} satisfies OxlintConfig['rules'];

const CONFLICTING_VITEST_RULES_FOR_TESTS_AND_HELPERS = {
  'vitest/no-hooks': 'off',
  'vitest/no-importing-vitest-globals': 'off',
} satisfies OxlintConfig['rules'];

const DUPLICATE_AND_DEPRECATED_RULES = {
  'typescript/no-var-requires': 'off',
  'unicorn/no-nested-ternary': 'off',
} satisfies OxlintConfig['rules'];

const RULES_OUTSIDE_THE_AUDIT_BASELINE = {
  'vitest/padding-around-after-each-blocks': 'off',
  'vitest/padding-around-all': 'off',
  'vitest/padding-around-before-all-blocks': 'off',
  'vitest/padding-around-before-each-blocks': 'off',
  'vitest/padding-around-describe-blocks': 'off',
  'vitest/padding-around-expect-groups': 'off',
} satisfies OxlintConfig['rules'];

const UNCONFIGURED_NOOP_RULES = {
  'no-restricted-exports': 'off',
  'no-restricted-properties': 'off',
} satisfies OxlintConfig['rules'];

const NAMED_EXPORT_AND_NODE_RULES = {
  'import/no-default-export': 'warn',
  'import/no-named-export': 'off',
  'import/no-nodejs-modules': 'off',
  'import/prefer-default-export': 'off',
} satisfies OxlintConfig['rules'];

const OXLINT_FALSE_POSITIVE_RULES = {
  'promise/prefer-await-to-then': 'off',
} satisfies OxlintConfig['rules'];

const RESTORED_AUDIT_RULES = {
  'import/no-dynamic-require': 'warn',
  'import/unambiguous': 'warn',
  'jsx-a11y/no-autofocus': 'warn',
  'max-depth': 'warn',
  'max-lines': 'warn',
  'max-statements': 'warn',
  'no-implicit-coercion': 'warn',
  'no-negated-condition': 'warn',
  'oxc/no-map-spread': 'warn',
  'react/jsx-boolean-value': 'warn',
  'react/jsx-props-no-spreading': 'warn',
  'react/no-multi-comp': 'warn',
  'typescript/require-await': 'warn',
  'unicorn/explicit-length-check': 'warn',
  'unicorn/max-nested-calls': 'warn',
  'unicorn/no-process-exit': 'warn',
  'unicorn/prefer-global-this': 'warn',
} satisfies OxlintConfig['rules'];

const RULES_REENABLED_BY_BASE_OVERRIDES = {
  'react/function-component-definition': 'off',
  'vitest/consistent-test-it': 'off',
  'vitest/prefer-called-exactly-once-with': 'off',
  'vitest/prefer-hooks-in-order': 'off',
  'vitest/prefer-hooks-on-top': 'off',
  'vitest/require-awaited-expect-poll': 'off',
} satisfies OxlintConfig['rules'];

const AUDIT_ONLY_VITEST_RULES = [
  'vitest/no-conditional-in-test',
  'vitest/prefer-called-times',
  'vitest/prefer-expect-assertions',
  'vitest/prefer-importing-vitest-globals',
  'vitest/prefer-lowercase-title',
  'vitest/prefer-strict-boolean-matchers',
  'vitest/require-hook',
  'vitest/valid-title',
] as const satisfies ReadonlyArray<keyof NonNullable<OxlintConfig['rules']>>;

const ULTRACITE_VITEST_RULES = [
  'vitest/consistent-each-for',
  'vitest/consistent-vitest-vi',
  'vitest/expect-expect',
  'vitest/hoisted-apis-on-top',
  'vitest/max-expects',
  'vitest/max-nested-describe',
  'vitest/no-alias-methods',
  'vitest/no-conditional-tests',
  'vitest/no-disabled-tests',
  'vitest/no-duplicate-hooks',
  'vitest/no-identical-title',
  'vitest/no-import-node-test',
  'vitest/no-interpolation-in-snapshots',
  'vitest/no-large-snapshots',
  'vitest/no-mocks-import',
  'vitest/no-standalone-expect',
  'vitest/no-test-prefixes',
  'vitest/no-test-return-statement',
  'vitest/no-unneeded-async-expect-function',
  'vitest/prefer-called-with',
  'vitest/prefer-comparison-matcher',
  'vitest/prefer-each',
  'vitest/prefer-equality-matcher',
  'vitest/prefer-expect-resolves',
  'vitest/prefer-expect-type-of',
  'vitest/prefer-snapshot-hint',
  'vitest/prefer-spy-on',
  'vitest/prefer-strict-equal',
  'vitest/prefer-to-be',
  'vitest/prefer-to-be-object',
  'vitest/prefer-to-contain',
  'vitest/prefer-to-have-been-called-times',
  'vitest/prefer-to-have-length',
  'vitest/require-local-test-context-for-concurrent-snapshots',
  'vitest/require-mock-type-parameters',
  'vitest/require-to-throw-message',
  'vitest/require-top-level-describe',
  'vitest/valid-describe-callback',
  'vitest/valid-expect',
  'vitest/valid-expect-in-promise',
  'vitest/warn-todo',
] as const satisfies ReadonlyArray<keyof NonNullable<OxlintConfig['rules']>>;

type TestOnlyVitestRule =
  | (typeof AUDIT_ONLY_VITEST_RULES)[number]
  | (typeof ULTRACITE_VITEST_RULES)[number];
type UltraciteVitestRule = (typeof ULTRACITE_VITEST_RULES)[number];

const RULES_REENABLED_IN_TEST_OVERRIDE: Partial<Record<TestOnlyVitestRule, 'off'>> = {};
const TEST_OVERRIDE_VITEST_RULES: Partial<Record<TestOnlyVitestRule, 'warn'>> = {};
const PROMOTED_VITEST_RULES: Partial<Record<UltraciteVitestRule, 'error'>> = {};
for (const rule of [...AUDIT_ONLY_VITEST_RULES, ...ULTRACITE_VITEST_RULES]) {
  RULES_REENABLED_IN_TEST_OVERRIDE[rule] = 'off';
  TEST_OVERRIDE_VITEST_RULES[rule] = 'warn';
}
for (const rule of ULTRACITE_VITEST_RULES) {
  PROMOTED_VITEST_RULES[rule] = 'error';
}

const TUNED_AUDIT_RULES = {
  'import/max-dependencies': ['warn', { ignoreTypeImports: true }],
  'import/no-unassigned-import': ['warn', { allow: ['server-only', 'client-only', '**/*.css'] }],
  'landmines/no-inline-hex-encoding': 'warn',
  'no-magic-numbers': [
    'warn',
    {
      ignore: [-1, 0, 1, 2],
      ignoreArrayIndexes: true,
      ignoreDefaultValues: true,
      ignoreEnums: true,
      ignoreNumericLiteralTypes: true,
      ignoreReadonlyClassProperties: true,
      ignoreTypeIndexes: true,
    },
  ],
  'react/jsx-max-depth': ['warn', { max: 4 }],
  'react/only-export-components': [
    'warn',
    {
      allowConstantExport: true,
      allowExportNames: [
        'alt',
        'contentType',
        'dynamic',
        'dynamicParams',
        'ensureStatic',
        'fetchCache',
        'generateImageMetadata',
        'generateMetadata',
        'generateSitemaps',
        'generateStaticParams',
        'generateViewport',
        'instant',
        'maxDuration',
        'metadata',
        'prefetch',
        'preferredRegion',
        'revalidate',
        'runtime',
        'size',
        'viewport',
      ],
    },
  ],
} satisfies OxlintConfig['rules'];

const config = defineConfig({
  ...baseConfig,
  categories: {
    correctness: 'warn',
    nursery: 'warn',
    pedantic: 'warn',
    perf: 'warn',
    restriction: 'warn',
    style: 'warn',
    suspicious: 'warn',
  },
  overrides: [
    ...baseConfig.overrides,
    {
      files: [...NEXT_ROUTE_DEFAULT_EXPORT_FILES, './*.config.{js,cjs,mjs,ts,cts,mts}'],
      rules: {
        'import/no-default-export': 'off',
      },
    },
    {
      files: ['types/**/*.d.ts', './vitest.setup.ts', 'src/vitest.setup.ts'],
      rules: {
        'import/no-unassigned-import': 'off',
      },
    },
    {
      files: ['./instrumentation-client.{js,ts}', 'src/instrumentation-client.{js,ts}'],
      rules: {
        'import/unambiguous': 'off',
      },
    },
    {
      files: ['components/ui/**', 'src/components/ui/**'],
      rules: {
        'react/jsx-props-no-spreading': 'off',
        'react/no-multi-comp': 'off',
        'react/only-export-components': 'off',
      },
    },
    {
      files: ['scripts/**'],
      rules: {
        'unicorn/no-process-exit': 'off',
      },
    },
    {
      files: TEST_FILES,
      rules: {
        ...TEST_OVERRIDE_VITEST_RULES,
        'max-lines': ['warn', 600],
        'max-statements': ['warn', 30],
        'no-magic-numbers': 'off',
        'vitest/prefer-expect-assertions': [
          'warn',
          {
            onlyFunctionsWithAsyncKeyword: true,
            onlyFunctionsWithExpectInCallback: true,
            onlyFunctionsWithExpectInLoop: true,
          },
        ],
        'vitest/valid-expect': ['error', { maxArgs: 2 }],
        'vitest/warn-todo': 'error',
      },
    },
    {
      files: VITEST_OVERRIDE_FILES,
      rules: {
        ...PROMOTED_VITEST_RULES,
        'vitest/valid-expect': ['error', { maxArgs: 2 }],
        'vitest/warn-todo': 'error',
      },
    },
  ],
  rules: {
    ...baseConfig.rules,
    ...OBSOLETE_STACK_RULES,
    ...BASE_ERROR_AND_FORMATTER_CONFLICTS,
    ...ES5_AND_CONFLICTING_STYLE_RULES,
    ...CONFLICTING_VITEST_RULES_FOR_TESTS_AND_HELPERS,
    ...DUPLICATE_AND_DEPRECATED_RULES,
    ...RULES_OUTSIDE_THE_AUDIT_BASELINE,
    ...UNCONFIGURED_NOOP_RULES,
    ...NAMED_EXPORT_AND_NODE_RULES,
    ...OXLINT_FALSE_POSITIVE_RULES,
    ...RESTORED_AUDIT_RULES,
    ...RULES_REENABLED_BY_BASE_OVERRIDES,
    ...RULES_REENABLED_IN_TEST_OVERRIDE,
    ...TUNED_AUDIT_RULES,
  },
});

export default config;
