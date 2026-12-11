// After the build: Astro's island loader puts a few small inline <script>s on pages with React islands (/glass).
// Instead of allowing inline scripts in general, add the hash of each one to the Content-Security-Policy in
// dist/_headers, so exactly these scripts run and nothing else inline does. JSON-LD blocks (structured data for
// search engines) aren't scripts that run, so they're left out.
import { readFileSync, writeFileSync, readdirSync, statSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { join } from 'node:path';

const dist = new URL('../dist/', import.meta.url).pathname;
const html = (dir) => readdirSync(dir).flatMap((f) => {
  const p = join(dir, f);
  return statSync(p).isDirectory() ? html(p) : p.endsWith('.html') ? [p] : [];
});

const hashes = new Set();
for (const file of html(dist)) {
  for (const [, body] of readFileSync(file, 'utf8').matchAll(/<script(?![^>]*\b(?:src=|type="application\/ld\+json"))[^>]*>([\s\S]*?)<\/script>/g)) {
    if (body.trim()) hashes.add(`'sha256-${createHash('sha256').update(body).digest('base64')}'`);
  }
}

const headers = join(dist, '_headers');
const text = readFileSync(headers, 'utf8').replace("script-src 'self'", `script-src 'self'${[...hashes].map((h) => ' ' + h).join('')}`);
writeFileSync(headers, text);
console.log(`csp: ${hashes.size} inline script hash(es) added to _headers`);
