import { createClient } from '@supabase/supabase-js';
// Only the public anon key is used; Row Level Security and database functions enforce every rule.
export const db: any = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL || 'http://localhost:54321',
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY || 'missing-key'
);
