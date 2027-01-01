import { cpSync, existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = dirname(fileURLToPath(import.meta.url));
const dist = join(root, 'dist');

if (existsSync(dist)) {
  rmSync(dist, { recursive: true, force: true });
}
mkdirSync(dist, { recursive: true });

const filesToCopy = [
  'index.html',
  'styles.css',
  'app.js',
  'config.js',
  'manifest.webmanifest',
  'sw.js',
  'icons',
];

for (const entry of filesToCopy) {
  cpSync(join(root, entry), join(dist, entry), { recursive: true });
}

const supabaseUrl = (process.env.SUPABASE_URL || '').trim();
const anonKey = (process.env.SUPABASE_ANON_KEY || '').trim();
if (supabaseUrl && anonKey) {
  const configJs = `window.SIMPLE_POS_DEFAULTS = ${JSON.stringify(
    { supabaseUrl, anonKey },
    null,
    2
  )};\n`;
  writeFileSync(join(dist, 'config.js'), configJs, 'utf8');
  console.log(
    'Built owner-view static PWA bundle into owner-view/dist/ (defaults: from env)'
  );
} else {
  console.log(
    'Built owner-view static PWA bundle into owner-view/dist/ (defaults: committed config.js)'
  );
}

