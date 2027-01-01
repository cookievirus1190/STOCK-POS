// Default backend config baked into the Owner View PWA.
// During `node build.mjs`, if both SUPABASE_URL and SUPABASE_ANON_KEY env vars
// are set, they override these values in dist/config.js.
window.SIMPLE_POS_DEFAULTS = {
  supabaseUrl: 'https://mxflxqlnciwcxwcqeuqz.supabase.co',
  anonKey: 'sb_publishable_Hc7TLo10xS9GbPD0pmgm6w_IBq-UGX6',
};
