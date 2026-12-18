const config = {
  blocking: 'error',
  noScore: true,
  ignore: {
    files: [
      'supabase/functions/**',
      'types/supabase.ts',
      'src/types/supabase.ts',
      '**/database.types.ts',
    ],
    overrides: [
      {
        files: ['components/ui/**', 'src/components/ui/**'],
        rules: ['react-doctor/only-export-components'],
      },
    ],
  },
  rules: {
    'react-doctor/auth-token-in-web-storage': 'error',
    'react-doctor/insecure-session-cookie': 'error',
    'react-doctor/nextjs-no-redirect-in-try-catch': 'error',
    'react-doctor/nextjs-no-use-search-params-without-suspense': 'error',
    'react-doctor/no-high-complexity-react-function': 'warn',
    'react-doctor/no-secrets-in-client-code': 'error',
    'react-doctor/public-env-secret-name': 'error',
    'react-doctor/raw-sql-injection-risk': 'error',
    'react-doctor/unsafe-json-in-html': 'error',
    'react-doctor/untrusted-redirect-following': 'error',
    'react-doctor/webhook-signature-risk': 'error',
    'react-doctor/window-open-without-noopener': 'error',
  },
};

export default config;
