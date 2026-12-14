import { SUPABASE_URL, SUPABASE_ANON_KEY, DEMO_MODE, isSupabaseConfigured } from './config.js';
let clientPromise;
export function isDemoMode(){ return DEMO_MODE || !isSupabaseConfigured(); }
export async function getSupabase(){
  if(isDemoMode()) return null;
  if(!clientPromise){
    clientPromise=import('https://esm.sh/@supabase/supabase-js@2').then(({createClient})=>
      createClient(SUPABASE_URL,SUPABASE_ANON_KEY,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}})
    );
  }
  return clientPromise;
}
