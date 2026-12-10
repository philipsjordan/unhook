// Turns what the cleaner found into plain-language cards, from trackers.json. Used by the page script (in the
// browser) and the static pages (at build time).
import type { Dissection, RemovedParam } from './cleaner.ts';

export type Severity = 'high' | 'medium' | 'low';
export interface Info {
  owner: string;
  what: string;
  reveals: string;
  severity: Severity;
  name?: string;
}

export interface Trackers {
  global: Record<string, Info>;
  prefixes: Record<string, Info>;
  sites: Record<string, Record<string, Info>>;
  pathRewrites: Record<string, Info>;
  textFragment: Info;
  redirects: Record<string, Info & { name: string }>;
  kept: Record<string, Record<string, string> | string>;
}

const unknown: Info = { owner: 'Unknown', what: 'A tracking parameter.', reveals: 'Where you came from.', severity: 'low' };

function byPrefix(table: Record<string, Info> | undefined, name: string): Info | undefined {
  if (!table) return undefined;
  if (table[name]) return table[name];
  const key = Object.keys(table).find((k) => k.endsWith('_') && name.startsWith(k));
  return key ? table[key] : undefined;
}

export function explainParam(t: Trackers, p: RemovedParam): Info {
  if (p.by === 'global') return byPrefix(t.global, p.name) ?? byPrefix(t.prefixes, p.name) ?? unknown;
  return byPrefix(t.sites[p.by], p.name) ?? byPrefix(t.global, p.name) ?? unknown;
}

export function explainKept(t: Trackers, sites: string[], name: string): string {
  for (const s of sites) {
    const table = t.kept[s];
    if (typeof table === 'object' && table[name]) return table[name];
  }
  return t.kept['*'] as string;
}

export interface Finding {
  kind: 'param' | 'redirect' | 'path' | 'fragment';
  label: string;
  info: Info;
}

/** Everything removed, in the order it appears: redirect wrappers first, then the path, parameters and fragment. */
export function findings(t: Trackers, d: Dissection): Finding[] {
  const out: Finding[] = d.hops.map((h) => {
    const info = t.redirects[h.id] ?? { ...unknown, name: h.id };
    return { kind: 'redirect' as const, label: info.name, info };
  });
  if (d.pathRewrite) out.push({ kind: 'path', label: 'Product name and click path', info: t.pathRewrites[d.pathRewrite.site] ?? unknown });
  for (const p of d.removedParams) out.push({ kind: 'param', label: p.raw.split('=')[0], info: explainParam(t, p) });
  if (d.textFragment) out.push({ kind: 'fragment', label: '#:~:text', info: t.textFragment });
  return out;
}

/** "3 trackers removed, 2 from Meta." */
export function summary(found: Finding[]): string {
  const n = found.length;
  if (n === 0) return 'This link is already clean. Nothing to remove.';
  const counts = new Map<string, number>();
  for (const f of found) counts.set(f.info.owner, (counts.get(f.info.owner) ?? 0) + 1);
  const [owner, k] = [...counts].sort((a, b) => b[1] - a[1])[0];
  const base = `${n} tracker${n === 1 ? '' : 's'} removed`;
  if (k < 2 || owner === 'Unknown' || owner === 'Marketing tags') return `${base}.`;
  return k === n ? `${base}, all from ${owner}.` : `${base}, ${k} from ${owner}.`;
}
