// Default empty config for local development.
// During `node build.mjs` (e.g. on Netlify), environment variables
// SUPABASE_URL and SUPABASE_ANON_KEY are written into dist/config.js.
window.SIMPLE_POS_DEFAULTS = {
  supabaseUrl: '',
  anonKey: '',
};
