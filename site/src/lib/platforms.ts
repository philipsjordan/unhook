// Every platform Unhook cleans, built from rules.json at build time. Logos come from simple-icons (CC0), inlined
// into the page; brands that aren't in simple-icons show as a plain name.
import * as simpleIcons from 'simple-icons';
import logosJSON from '@iconify-json/logos/icons.json';
import { rules, trackers } from './data.ts';
import type { Info } from './explain.ts';

export interface Platform {
  id: string;
  name: string;
  kind: 'site' | 'redirect' | 'tool';
  /** SVG path on a 24×24 grid, when simple-icons has the brand. */
  logo?: string;
  /** The brand colour from simple-icons ("FF0000"), for coloured icon tiles. */
  hex?: string;
  domains: string[];
  /** What gets removed, as parameter names (prefixes end in "_" or "*"). */
  removes: { name: string; info?: Info }[];
  /** Redirect wrappers it unwraps. */
  unwraps: string[];
  /** The path gets shortened (Amazon). */
  rewrites?: Info;
}

const siteNames: Record<string, [string, string?]> = {
  youtube: ['YouTube', 'youtube'],
  spotify: ['Spotify', 'spotify'],
  x: ['X', 'x'],
  instagram: ['Instagram', 'instagram'],
  threads: ['Threads', 'threads'],
  facebook: ['Facebook', 'facebook'],
  linkedin: ['LinkedIn'],
  reddit: ['Reddit', 'reddit'],
  tiktok: ['TikTok', 'tiktok'],
  pinterest: ['Pinterest', 'pinterest'],
  snapchat: ['Snapchat', 'snapchat'],
  twitch: ['Twitch', 'twitch'],
  tumblr: ['Tumblr', 'tumblr'],
  quora: ['Quora', 'quora'],
  vimeo: ['Vimeo', 'vimeo'],
  soundcloud: ['SoundCloud', 'soundcloud'],
  apple: ['Apple Music & App Store', 'apple'],
  substack: ['Substack', 'substack'],
  medium: ['Medium', 'medium'],
  steam: ['Steam', 'steam'],
  figma: ['Figma', 'figma'],
  amazon: ['Amazon'],
};

/** Redirect-only platforms (no site rules of their own). */
const redirectNames: Record<string, [string, string?]> = {
  'outlook-safelinks': ['Outlook Safe Links'],
  google: ['Google Search', 'google'],
  bing: ['Bing'],
  duckduckgo: ['DuckDuckGo', 'duckduckgo'],
  slack: ['Slack'],
};

/** Ad, analytics and email tools whose parameters Unhook removes everywhere. */
const tools: { id: string; name: string; icon?: string; params: string[] }[] = [
  { id: 'google-ads', name: 'Google Ads', icon: 'googleads', params: ['gclid', 'gclsrc', 'dclid', 'gbraid', 'wbraid', 'gad_source', 'srsltid'] },
  { id: 'google-analytics', name: 'Google Analytics', icon: 'googleanalytics', params: ['_gl', 'utm_'] },
  { id: 'meta-ads', name: 'Meta Ads', icon: 'meta', params: ['fbclid'] },
  { id: 'microsoft-ads', name: 'Microsoft Advertising', params: ['msclkid'] },
  { id: 'tiktok-ads', name: 'TikTok Ads', icon: 'tiktok', params: ['ttclid'] },
  { id: 'x-ads', name: 'X Ads', icon: 'x', params: ['twclid', 'ref_src', 'ref_url'] },
  { id: 'linkedin-ads', name: 'LinkedIn Ads', params: ['li_fat_id'] },
  { id: 'pinterest-ads', name: 'Pinterest Ads', icon: 'pinterest', params: ['epik'] },
  { id: 'snapchat-ads', name: 'Snapchat Ads', icon: 'snapchat', params: ['sccid'] },
  { id: 'yandex', name: 'Yandex Direct', params: ['yclid'] },
  { id: 'mailchimp', name: 'Mailchimp', icon: 'mailchimp', params: ['mc_cid', 'mc_eid'] },
  { id: 'hubspot', name: 'HubSpot', icon: 'hubspot', params: ['_hsenc', '_hsmi', '__hstc', '__hssc', '__hsfp', 'hsctatracking', 'hsa_'] },
  { id: 'marketo', name: 'Marketo', params: ['mkt_tok'] },
  { id: 'klaviyo', name: 'Klaviyo', params: ['_kx'] },
  { id: 'activecampaign', name: 'ActiveCampaign', params: ['vgo_ee'] },
  { id: 'mailerlite', name: 'MailerLite', params: ['ml_subscriber', 'ml_subscriber_hash'] },
  { id: 'bronto', name: 'Oracle Bronto', params: ['_bta_tid', '_bta_c'] },
  { id: 'omeda', name: 'Omeda', params: ['oly_anon_id', 'oly_enc_id'] },
  { id: 'vero', name: 'Vero', params: ['vero_id', 'vero_conv'] },
  { id: 'matomo', name: 'Matomo', icon: 'matomo', params: ['pk_', 'mtm_'] },
  { id: 'impact', name: 'Impact', params: ['irclickid'] },
  { id: 'aliexpress', name: 'AliExpress', icon: 'aliexpress', params: ['spm', 'scm'] },
];

const bySlug = new Map<string, { path: string; hex: string }>();
for (const icon of Object.values(simpleIcons) as { slug?: string; path?: string; hex?: string }[]) {
  if (icon && icon.slug && icon.path) bySlug.set(icon.slug, { path: icon.path, hex: icon.hex ?? '' });
}
export const logo = (slug?: string) => (slug ? bySlug.get(slug)?.path : undefined);

// Brands simple-icons no longer carries, from the svg-logos set (@iconify-json/logos, CC0), made one colour: every
// shape joined into one path, drawn in currentColor like the rest. Their canvas isn't 24×24, so the path is written
// "@<width> <height>|<d>" and Logo.astro reads the size from it.
const logos = logosJSON as unknown as { width?: number; height?: number; icons: Record<string, { body: string; width?: number; height?: number }> };
const mono = (name: string) => {
  const icon = logos.icons[name];
  if (!icon) return undefined;
  const d = [...icon.body.matchAll(/<path[^>]*\sd="([^"]+)"/g)].map((m) => m[1]).join(' ');
  return `@${icon.width ?? logos.width ?? 256} ${icon.height ?? logos.height ?? 256}|${d}`;
};
const extraLogos: Record<string, string> = {
  linkedin: 'linkedin-icon',
  'linkedin-ads': 'linkedin-icon',
  slack: 'slack-icon',
  'microsoft-ads': 'microsoft-icon',
  'outlook-safelinks': 'microsoft-icon',
  bing: 'bing',
};
export const brandHex = (slug?: string) => (slug ? bySlug.get(slug)?.hex : undefined);

// fill in a logo for brands simple-icons doesn't have
const withLogo = <T extends { id: string; logo?: string }>(p: T): T => (p.logo || !extraLogos[p.id] ? p : { ...p, logo: mono(extraLogos[p.id]) });

const globalInfo = (name: string): Info | undefined => trackers.global[name] ?? trackers.prefixes[name];

function domainsOf(r: { domains?: string[]; hostPattern?: string }, fallback: string): string[] {
  if (r.domains?.length) return r.domains;
  return [`${fallback}.* (every country)`];
}

export const platforms: Platform[] = ([
  ...rules.sites.map((s) => {
    const [name, slug] = siteNames[s.id] ?? [s.id];
    return {
      id: s.id,
      name,
      kind: 'site' as const,
      logo: logo(slug),
      hex: brandHex(slug),
      domains: domainsOf(s, s.id),
      removes: [...(s.params ?? []), ...(s.prefixes ?? [])].map((n) => ({ name: n, info: trackers.sites[s.id]?.[n] })),
      unwraps: rules.redirects.filter((r) => r.id === s.id).flatMap((r) => r.domains ?? []),
      rewrites: s.pathRewrite ? trackers.pathRewrites[s.id] : undefined,
    };
  }),
  ...rules.redirects
    .filter((r) => redirectNames[r.id])
    .map((r) => {
      const [name, slug] = redirectNames[r.id];
      return { id: r.id, name, kind: 'redirect' as const, logo: logo(slug), hex: brandHex(slug), domains: domainsOf(r, r.id), removes: [], unwraps: r.domains ?? [`${r.id}.*`] };
    }),
  ...tools.map((t) => ({
    id: t.id,
    name: t.name,
    kind: 'tool' as const,
    logo: logo(t.icon),
    hex: brandHex(t.icon),
    domains: [],
    removes: t.params.map((n) => ({ name: n, info: globalInfo(n) })),
    unwraps: [],
  })),
] as Platform[]).map(withLogo);

/** Parameters removed on every site, whatever platform they come from. */
export const everywhere = [
  ...rules.global.params.map((n) => ({ name: n, info: trackers.global[n] })),
  ...rules.global.prefixes.map((n) => ({ name: `${n}*`, info: trackers.prefixes[n] })),
];
