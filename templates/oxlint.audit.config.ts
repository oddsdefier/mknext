import { defineConfig } from 'oxlint';
import type { OxlintConfig } from 'oxlint';

import baseConfig from './oxlint.config.ts';

const findTestFiles = () => {
  for (const override of baseConfig.overrides) {
    if (Object.hasOwn(override.rules, 'vitest/consistent-test-it')) {
      return override.files;
    }
  }
  throw new Error('Expected test override in oxlint.config.ts.');
};
const TEST_FILES = findTestFiles();

const NEXT_ROUTE_DEFAULT_EXPORT_FILES = [
  '{app,src/app}/**/{page,layout,loading,error,global-error,not-found,global-not-found,template,default,manifest,robots,sitemap,icon,apple-icon,opengraph-image,twitter-image,forbidden,unauthorized}.{js,jsx,ts,tsx}',
];

const OBSOLETE_STACK_RULES = {
  'oxc/no-async-endpoint-handlers': 'off',
  'react/forbid-component-props': 'off',
  'react/jsx-filename-extension': 'off',
  'react/jsx-no-literals': 'off',
} satisfies OxlintConfig['rules'];

const BASE_ERROR_AND_FORMATTER_CONFLICTS = {
  'no-duplicate-imports': 'off',
  'no-inline-comments': 'off',
  'typescript/explicit-function-return-type': 'off',
  'typescript/explicit-module-boundary-types': 'off',
  'typescript/no-invalid-void-type': 'off',
  'typescript/non-nullable-type-assertion-style': 'off',
  'typescript/prefer-return-this-type': 'off',
  'typescript/strict-void-return': 'off',
  'unicorn/no-instanceof-array': 'off',
  'unicorn/no-instanceof-builtins': 'off',
  'unicorn/number-literal-case': 'off',
  'unicorn/prefer-reflect-apply': 'off',
  'vitest/prefer-import-in-mock': 'off',
  'vitest/prefer-mock-promise-shorthand': 'off',
  'vitest/prefer-mock-return-shorthand': 'off',
  'vitest/require-test-timeout': 'off',
} satisfies OxlintConfig['rules'];

const ES5_AND_CONFLICTING_STYLE_RULES = {
  'block-scoped-var': 'off',
  'func-style': 'off',
  'init-declarations': 'off',
  'no-continue': 'off',
  'no-ternary': 'off',
  'no-underscore-dangle': 'off',
  'no-undefined': 'off',
  'no-void': 'off',
  'one-var': 'off',
  'oxc/no-async-await': 'off',
  'oxc/no-optional-chaining': 'off',
  'oxc/no-rest-spread-properties': 'off',
  'typescript/promise-function-async': 'off',
  'unicorn/no-null': 'off',
  'vars-on-top': 'off',
} satisfies OxlintConfig['rules'];

const CONFLICTING_VITEST_RULES_FOR_TESTS_AND_HELPERS = {
  'vitest/no-hooks': 'off',
  'vitest/no-importing-vitest-globals': 'off',
  'vitest/prefer-called-once': 'off',
  'vitest/prefer-describe-function-title': 'off',
  'vitest/prefer-to-be-falsy': 'off',
  'vitest/prefer-to-be-truthy': 'off',
  'vitest/warn-todo': 'off',
} satisfies OxlintConfig['rules'];

const DUPLICATE_AND_DEPRECATED_RULES = {
  'no-eq-null': 'off',
  'react/exhaustive-effect-dependencies': 'off',
  'react/hooks': 'off',
  'require-await': 'off',
  'typescript/ban-types': 'off',
  'typescript/no-empty-interface': 'off',
  'typescript/no-implied-eval': 'off',
  'typescript/no-var-requires': 'off',
  'typescript/prefer-promise-reject-errors': 'off',
  'typescript/prefer-ts-expect-error': 'off',
  'unicorn/no-anonymous-default-export': 'off',
  'unicorn/no-lonely-if': 'off',
  'unicorn/no-negated-condition': 'off',
  'unicorn/no-nested-ternary': 'off',
  'unicorn/no-static-only-class': 'off',
  'unicorn/no-unnecessary-await': 'off',
  'unicorn/prefer-array-find': 'off',
  'unicorn/prefer-includes': 'off',
  'unicorn/prefer-string-starts-ends-with': 'off',
  'vitest/no-focused-tests': 'off',
} satisfies OxlintConfig['rules'];

const RULES_OUTSIDE_THE_AUDIT_BASELINE = {
  'typescript/no-unsafe-class-instance-assignment': 'off',
  'vitest/padding-around-after-each-blocks': 'off',
  'vitest/padding-around-all': 'off',
  'vitest/padding-around-before-all-blocks': 'off',
  'vitest/padding-around-before-each-blocks': 'off',
  'vitest/padding-around-describe-blocks': 'off',
  'vitest/padding-around-expect-groups': 'off',
} satisfies OxlintConfig['rules'];

const NAMED_EXPORT_AND_NODE_RULES = {
  'import/no-default-export': 'warn',
  'import/no-named-export': 'off',
  'import/no-nodejs-modules': 'off',
  'import/prefer-default-export': 'off',
} satisfies OxlintConfig['rules'];

const OXLINT_FALSE_POSITIVE_RULES = {
  'promise/prefer-await-to-then': 'off',
  'typescript/consistent-return': 'off',
} satisfies OxlintConfig['rules'];

const EMPTY_CATCH_RETURN_WORKAROUND_RULES = {
  'no-useless-return': 'off',
} satisfies OxlintConfig['rules'];

const RULES_REENABLED_BY_BASE_OVERRIDES = {
  'react/function-component-definition': 'off',
  'typescript/only-throw-error': 'off',
  'vitest/consistent-test-it': 'off',
  'vitest/prefer-called-exactly-once-with': 'off',
  'vitest/prefer-hooks-in-order': 'off',
  'vitest/prefer-hooks-on-top': 'off',
  'vitest/require-awaited-expect-poll': 'off',
} satisfies OxlintConfig['rules'];

const RULES_REENABLED_IN_TEST_OVERRIDE = {
  'vitest/require-hook': 'off',
  'vitest/require-top-level-describe': 'off',
} satisfies OxlintConfig['rules'];

const TUNED_AUDIT_RULES = {
  'import/no-unassigned-import': ['warn', { allow: ['server-only', '**/*.css'] }],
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
        'revalidate',
        'runtime',
        'size',
        'viewport',
      ],
    },
  ],
  'unicorn/no-useless-undefined': ['warn', { checkArguments: false }],
  'vitest/valid-expect': ['warn', { maxArgs: 2 }],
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
      files: ['**/*.{ts,tsx,mts,cts}'],
      rules: {
        'unicorn/no-this-assignment': 'off',
      },
    },
    {
      files: [
        ...NEXT_ROUTE_DEFAULT_EXPORT_FILES,
        './*.config.{js,cjs,mjs,ts,cts,mts}',
      ],
      rules: {
        'import/no-default-export': 'off',
      },
    },
    {
      files: ['types/**/*.d.ts', './vitest.setup.ts'],
      rules: {
        'import/no-unassigned-import': 'off',
      },
    },
    {
      files: TEST_FILES,
      rules: {
        'vitest/require-hook': 'warn',
        'vitest/require-top-level-describe': 'warn',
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
    ...NAMED_EXPORT_AND_NODE_RULES,
    ...OXLINT_FALSE_POSITIVE_RULES,
    ...EMPTY_CATCH_RETURN_WORKAROUND_RULES,
    ...RULES_REENABLED_BY_BASE_OVERRIDES,
    ...RULES_REENABLED_IN_TEST_OVERRIDE,
    ...TUNED_AUDIT_RULES,
    'prefer-object-spread': 'off',
    'react/hook-use-state': 'off',
  },
});

export default config;
