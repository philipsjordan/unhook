import { defineConfig } from 'astro/config';

// Plain static output, like byjordan-site: every page is built to HTML in dist/ (Cloudflare-ready, see wrangler.jsonc).
export default defineConfig({
  site: 'https://unhook.app', // placeholder, keep in sync with src/config.ts
  output: 'static',
  devToolbar: { enabled: false },
  // every script and stylesheet as its own file, so the Content-Security-Policy in public/_headers can stay strict
  build: { inlineStylesheets: 'never' },
  vite: {
    build: { assetsInlineLimit: 0 },
    // rules.json, trackers.json and cases.json live in the app's Sources folder, one level up
    server: { fs: { allow: ['..'] } },
  },
});
