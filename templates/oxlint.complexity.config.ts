import baseConfig from './oxlint.config.ts';

const config = {
  ...baseConfig,
  rules: {
    ...baseConfig.rules,
    'eslint/complexity': ['warn', { max: 15 }],
  },
};

export default config;
