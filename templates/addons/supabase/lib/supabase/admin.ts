import 'server-only';
import { createClient } from '@supabase/supabase-js';

import { getClientEnv } from '@/lib/env.client';
import { getServerEnv } from '@/lib/env.server';

export function createAdminClient() {
  if ('window' in globalThis) {
    throw new Error('createAdminClient must only run on the server.');
  }
  const clientEnv = getClientEnv();
  const serverEnv = getServerEnv();
  return createClient(clientEnv.NEXT_PUBLIC_SUPABASE_URL, serverEnv.SUPABASE_SECRET_KEY, {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
    },
  });
}
