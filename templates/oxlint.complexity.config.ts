import type { OxlintConfig } from 'oxlint';

import * as project from './oxlint.config.ts';

const profiles: { default: OxlintConfig; complexityScope?: OxlintConfig } = project;
const scope = profiles.complexityScope ?? profiles.default;

const config = {
  ...scope,
  rules: {
    ...scope.rules,
    'eslint/complexity': ['warn', { max: 15 }],
  },
};

export default config;
