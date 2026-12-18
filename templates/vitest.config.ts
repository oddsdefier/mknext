import path from 'node:path';

import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

const rootAlias = { '@': import.meta.dirname };

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: rootAlias,
  },
  test: {
    coverage: {
      provider: 'v8',
      reporter: ['text', 'lcov'],
      exclude: ['**/*.test.*', 'vitest.*.ts', '*.config.*'],
    },
    projects: [
      {
        extends: true,
        resolve: {
          alias: {
            ...rootAlias,
            'server-only': path.resolve(import.meta.dirname, './vitest.server-only.ts'),
          },
        },
        test: {
          name: 'server',
          environment: 'node',
          include: ['**/*.{test,integration}.ts', '**/*.server.test.{ts,tsx}'],
          exclude: ['**/*.browser.test.*', 'e2e/**', 'node_modules/**'],
        },
      },
      {
        extends: true,
        test: {
          name: 'client',
          environment: 'jsdom',
          setupFiles: ['./vitest.setup.ts'],
          include: ['**/*.test.tsx'],
          exclude: ['**/*.server.test.tsx', '**/*.browser.test.*', 'e2e/**', 'node_modules/**'],
        },
      },
    ],
  },
});
