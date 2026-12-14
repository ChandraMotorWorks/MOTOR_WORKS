export const SHOP_NAME = 'Chandra Motor Works';

export const SUPABASE_URL =
    'https://wkldbnkystsqroofvaba.supabase.co';

export const SUPABASE_ANON_KEY =
    'sb_publishable_Con6nSBq4lFs1A2K6jAP4w_o2fY81K2';

export const DEMO_MODE = false;
export const isSupabaseConfigured = () =>
  /^https:\/\/[a-z0-9-]+\.supabase\.co$/i.test(SUPABASE_URL) &&
  !SUPABASE_URL.includes('YOUR-PROJECT') &&
  SUPABASE_ANON_KEY.length > 30 && !SUPABASE_ANON_KEY.includes('YOUR_');
