import type { OxlintConfig, OxlintOverride } from 'oxlint';
import { defineConfig } from 'oxlint';

import baseConfig from './oxlint.config.ts';

const base: OxlintConfig = baseConfig;
const complexityOff: NonNullable<OxlintOverride['rules']> = { 'eslint/complexity': 'off' };
const overrides: Array<OxlintOverride> = [];
for (const override of base.overrides ?? []) {
  const rule = override.rules?.['eslint/complexity'] ?? override.rules?.complexity;
  if (rule !== 'off' && rule !== 'allow' && rule !== 0) {
    continue;
  }
  const entry: OxlintOverride = { files: override.files, rules: complexityOff };
  if (override.excludeFiles) {
    entry.excludeFiles = override.excludeFiles;
  }
  overrides.push(entry);
}

const config = defineConfig({
  categories: { correctness: 'off' },
  ignorePatterns: base.ignorePatterns,
  overrides,
  plugins: [],
  rules: {
    'eslint/complexity': ['warn', { max: 15 }],
  },
});

export default config;
