import { defineConfig } from 'astro/config';
import react from '@astrojs/react';
import tailwindcss from '@tailwindcss/vite';

// Plain static output, like byjordan-site: every page is built to HTML in dist/ (Cloudflare-ready, see wrangler.jsonc).
export default defineConfig({
  site: 'https://unhook.app', // placeholder, keep in sync with src/config.ts
  output: 'static',
  devToolbar: { enabled: false },
  // React only renders the Liquid Glass controls on /glass (islands); every other page stays plain HTML
  integrations: [react()],
  // every script and stylesheet as its own file, so the Content-Security-Policy in public/_headers can stay strict
  build: { inlineStylesheets: 'never' },
  vite: {
    build: { assetsInlineLimit: 0 },
    plugins: [tailwindcss()],
    // pre-bundle React's CommonJS entry points for the dev server, or the glass islands can't hydrate
    optimizeDeps: { include: ['react', 'react-dom', 'react-dom/client', 'react/jsx-runtime', '@ui-sdk/react/button'] },
    // rules.json, trackers.json and cases.json live in the app's Sources folder, one level up
    server: { fs: { allow: ['..'] } },
  },
});
