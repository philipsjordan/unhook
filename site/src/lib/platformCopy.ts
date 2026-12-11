// The words on each platform page (/platforms/<id>), built at build time from that platform's own data: its trackers
// and what each reveals, who reads them, its domains, what it keeps, and a real before-and-after link run through
// the cleaner. Sentences vary per page (picked by the platform's id), so the 49 pages read as their own pages, not
// one template with the name swapped. Nothing here is invented: every claim comes from rules.json or trackers.json.
import { platforms, type Platform } from './platforms.ts';
import { cleaner, trackers, examples } from './data.ts';
import { findings, type Info } from './explain.ts';
import { pieces } from './segments.ts';

export type Sev = 'low' | 'medium' | 'high';
const rank: Record<Sev, number> = { high: 0, medium: 1, low: 2 };
const words = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve'];

const lc = (s: string) => s.charAt(0).toLowerCase() + s.slice(1);
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const noDot = (s: string) => s.replace(/\.\s*$/, '');
const list = (xs: string[]) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`);
const num = (n: number) => words[n] ?? String(n);
// "a YouTube link", "an Amazon link", "an X link"
const an = (name: string) => (/^[aeiou]/i.test(name) || /^X\b/.test(name) ? 'an' : 'a');
// "gclid, dclid and gbraid", or "gclid, dclid, gbraid and more" when there are more
const some = (names: string[], total: number) => (total > names.length ? `${names.join(', ')} and more` : list(names));
// a product named "… Links" doesn't need "links" after it
const links = (name: string) => (/links$/i.test(name) ? name : `${name} links`);
// "The si tag": a parameter name never starts a sentence on its own
export const label = (name: string) => (name.endsWith('_') ? `${name}*` : name);
// the same platform always gets the same variant
const pick = <T,>(id: string, salt: string, xs: T[]): T => {
  let h = 7;
  for (const c of id + salt) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  return xs[h % xs.length];
};

export interface Tracker {
  name: string;
  info: Info;
}
export interface Example {
  shared: string;
  clean: string;
  /** the shared link in pieces: removed ones carry their risk */
  parts: { text: string; sev?: Sev }[];
}
export interface Faq {
  q: string;
  a: string;
}
export interface PlatformPage {
  p: Platform;
  title: string;
  description: string;
  h1: string;
  lede: string;
  trackersTitle: string;
  trackers: Tracker[];
  top: Sev;
  why: string;
  keeps: string;
  example?: Example;
  faq: Faq[];
  related: Platform[];
}

const unknown: Info = { owner: 'Unknown', what: 'A tracking parameter.', reveals: 'Where you came from.', severity: 'low' };
const realOwners = (ts: Tracker[]) => [...new Set(ts.map((t) => t.info.owner).filter((o) => o && !['Unknown', 'Marketing tags'].includes(o)))];
const realDomains = (p: Platform) => p.domains.map((d) => d.split(' ')[0]).filter((d) => /^[a-z0-9.-]+\.[a-z]{2,}$/i.test(d));

// A link to show before and after: the site's own example if there is one, otherwise one made of its domain and its
// trackers. It's only shown if the cleaner really removes them, so the page never shows a clean link that isn't.
function exampleFor(p: Platform, ts: Tracker[]): Example | undefined {
  const own = examples.find((e) => e.id === p.id || `${e.id}-safelinks` === p.id);
  let url = own?.url;
  if (!url && p.kind !== 'redirect' && ts.length) {
    const host = p.kind === 'tool' ? 'shop.example.com' : realDomains(p)[0];
    if (!host) return undefined;
    const value = (n: string, i: number) => (/^\d/.test(n) ? `${i + 1}` : `unhook${i + 1}demo`);
    const params = ts.slice(0, 4).map((t, i) => {
      const n = t.name.endsWith('_') ? `${t.name}source` : t.name.replace(/\*$/, 'id');
      return `${n}=${value(n, i)}`;
    });
    const path = p.kind === 'tool' ? '/sale' : '/share/demo123';
    url = `https://${p.kind === 'tool' || host.split('.').length > 2 ? host : `www.${host}`}${path}?${params.join('&')}`;
  }
  if (!url) return undefined;
  const d = cleaner.dissect(url);
  if (!d || d.removed === 0 || d.url === url) return undefined;
  const found = findings(trackers, d);
  const parts = pieces(d).map((q) => ({ text: q.text, sev: q.role === 'removed' && q.finding !== undefined ? (found[q.finding]?.info.severity as Sev) : undefined }));
  return { shared: d.hops.length ? d.input : d.target, clean: d.url, parts: d.hops.length ? [{ text: d.input, sev: 'medium' }] : parts };
}

function keptFor(p: Platform): { name: string; text: string }[] {
  const table = trackers.kept[p.id];
  return typeof table === 'object' ? Object.entries(table).slice(0, 3).map(([name, text]) => ({ name, text })) : [];
}

export function pageFor(p: Platform): PlatformPage {
  const ts: Tracker[] = [...p.removes]
    .map((r) => ({ name: label(r.name), info: r.info ?? unknown }))
    .sort((a, b) => rank[a.info.severity as Sev] - rank[b.info.severity as Sev]);
  const n = ts.length;
  const top = (ts[0]?.info.severity ?? (p.unwraps.length ? 'medium' : 'low')) as Sev;
  const owners = realOwners(ts);
  const first = ts[0];
  const names3 = ts.slice(0, 3).map((t) => t.name);
  const domains = realDomains(p);
  const highs = ts.filter((t) => t.info.severity === 'high');
  const kept = keptFor(p);

  // ---- title, description, heading, opening line
  let title: string, description: string, h1: string, lede: string, trackersTitle: string;
  if (p.kind === 'redirect') {
    title = `Unwrap ${links(p.name)} to the real page`;
    description = `${p.name} wraps links so every click passes through it first. See what that detour records, and how Unhook goes straight to the real page.`;
    h1 = pick(p.id, 'h1', [`Unwrap ${links(p.name)}`, `Skip the ${p.name} detour`]);
    lede = pick(p.id, 'lede', [
      `${p.name} wraps the links you click so they pass through ${p.unwraps[0] ? `${p.unwraps[0]}` : p.name} before the real page. That detour can log the click, and it hides where the link actually goes.`,
      `${cap(an(p.name))} ${p.name} link isn't the page you'll land on: it's a hop through ${p.unwraps[0] ?? p.name} that records the click on the way. Unhook reads the real address out of it and gives you that instead.`,
    ]);
    trackersTitle = 'What the wrapper hides';
  } else if (p.kind === 'tool') {
    title = `Remove ${p.name} tags from links: ${some(names3, n)}`;
    description = `${p.name} adds ${some(names3, n)} to links, on any site. See what ${n === 1 ? 'it reveals' : 'each one reveals'} and strip ${n === 1 ? 'it' : 'them'} from a link before you share it.`;
    h1 = pick(p.id, 'h1', [`Strip ${p.name} tags`, `${p.name} tags, removed`]);
    lede = pick(p.id, 'lede', [
      `${p.name} puts ${n === 1 ? `the ${first.name} tag` : `${num(n)} tags`} on the links in its ads and emails, whatever site they point to. ${first ? `The ${first.name} tag is the one that matters. ${first.info.reveals}` : ''}`,
      `Click a link from ${p.name} and it arrives with ${some(names3, n)} attached. Share it on, and you share ${n === 1 ? 'that tag' : 'those tags'} too. ${first ? `What ${first.name} gives away: ${lc(noDot(first.info.reveals))}.` : ''}`,
    ]);
    trackersTitle = `The tag${n === 1 ? '' : 's'} ${p.name} adds`;
  } else {
    title = `Remove tracking from ${links(p.name)}: ${some(names3, n)}`;
    description = `${p.name} adds ${num(n)} tracking tag${n === 1 ? '' : 's'} to the links you share${names3.length ? `, like ${list(names3.slice(0, 2))}` : ''}. See what each one reveals about you, and get the link back clean.`;
    h1 = pick(p.id, 'h1', [`Clean ${links(p.name)}`, `What's in ${an(p.name)} ${p.name} link`, `${links(p.name)}, without the tracking`]);
    const worst = highs[0] ?? first;
    lede = pick(p.id, 'lede', [
      `Share something from ${p.name} and the link picks up ${n === 1 ? 'a tag' : `${num(n)} tags`} on the way out. ${worst ? `The ${worst.name} tag is the one to watch. ${worst.info.reveals}` : ''}`,
      `${cap(an(p.name))} ${p.name} link carries more than the page: ${num(n)} tracking tag${n === 1 ? '' : 's'} ride${n === 1 ? 's' : ''} along. ${worst ? `The one that matters most is ${worst.name}. ${worst.info.reveals}` : ''}`,
      `Every ${p.name} share link comes with ${n === 1 ? 'something extra' : `${num(n)} extras`} attached. ${worst ? `What ${worst.name} gives away: ${lc(noDot(worst.info.reveals))}.` : ''}`,
    ]);
    trackersTitle = pick(p.id, 'tt', [`What's in ${an(p.name)} ${p.name} link`, `The tags ${p.name} adds`, `What ${p.name} attaches`]);
  }

  // ---- why it matters, from the worst risk and who reads it
  const by = owners.length ? `${list(owners)} read${owners.length === 1 ? 's' : ''} ${n === 1 ? 'it' : 'them'}. ` : '';
  const why =
    p.kind === 'redirect'
      ? `Every click through ${p.name} can be recorded before you reach the page, and the address you share is the wrapper, not the destination. Unhook takes the real link out of it without visiting ${p.unwraps[0] ?? p.name}, so nothing is logged and nobody else gets the wrapper.`
      : top === 'high'
        ? `${by}${highs.length === 1 ? `The ${highs[0].name} tag points` : `The ${list(highs.map((h) => h.name))} tags point`} back to a person: your account or the device you shared from. Whoever opens your link can be tied to you, and to each other.`
        : top === 'medium'
          ? `${by}None of them names you outright, but together they add to a profile: where the link came from, how it travels and who clicks it.`
          : `${by}On their own these are bookkeeping for ${p.name}. They still make the link longer, and they add to what gets collected every time someone opens it.`;

  // ---- what stays
  const keeps = kept.length
    ? `${cap(p.kind === 'tool' ? 'Unhook' : 'Unhook')} leaves the parts the link needs: ${list(kept.map((k) => `${k.name} (${lc(noDot(k.text))})`))}. Everything else ${p.name} added comes off.`
    : p.kind === 'redirect'
      ? `The link you get is the real one, exactly as the sender meant it, with its own trackers removed too if Unhook knows them.`
      : `Everything that makes the link work stays: the page itself, and anything it needs to open the right thing. Only the ${n === 1 ? 'tag above comes' : 'tags above come'} off.`;

  // ---- questions people search for
  const faq: Faq[] = [];
  if (first && p.kind !== 'redirect') faq.push({ q: `What is ${first.name} in ${an(p.name)} ${p.name} link?`, a: `${noDot(first.info.what)}. ${first.info.reveals}` });
  if (ts[1] && p.kind !== 'redirect') faq.push({ q: `What does ${ts[1].name} mean?`, a: `${noDot(ts[1].info.what)}. ${ts[1].info.reveals}` });
  if (p.kind === 'redirect') faq.push({ q: `Is it safe to skip ${p.name}?`, a: `Unhook reads the destination that's already written inside the wrapped link. It doesn't open the link or contact ${p.name}, so the click isn't recorded, and you land on the same page.` });
  faq.push({
    q: `Will ${an(p.name) === 'an' ? 'an' : 'a'} ${p.name} link still work without ${p.kind === 'redirect' ? 'the wrapper' : n === 1 ? 'it' : 'them'}?`,
    a: p.kind === 'redirect' ? 'Yes. You go straight to the page the link was pointing at.' : `Yes. ${kept.length ? `The parts the link needs stay (${list(kept.map((k) => k.name))}), and the page opens the same.` : `The page opens exactly the same; only the tracking ${n === 1 ? 'tag is' : 'tags are'} removed.`}`,
  });
  faq.push({
    q: 'What does Unhook cost?',
    a: 'Nothing. Privacy should never cost you anything, so Unhook is free and open source: no account, no ads, no tracking of its own, and it never goes online.',
  });
  faq.push({
    q: pick(p.id, 'faq', [`How do I remove ${p.name} tracking automatically?`, `Can I clean ${links(p.name)} without pasting them?`]),
    a: `Unhook sits in your Mac's menu bar and cleans every link the moment you copy it, ${p.name} links included. It's free and open source, and it never goes online.`,
  });

  // ---- related: others of the same kind, the ones next to it in the list
  const same = platforms.filter((o) => o.kind === p.kind && o.id !== p.id);
  const at = Math.max(0, platforms.filter((o) => o.kind === p.kind).findIndex((o) => o.id === p.id));
  const related = Array.from({ length: Math.min(6, same.length) }, (_, i) => same[(at + i) % same.length]);

  return { p, title, description, h1, lede, trackersTitle, trackers: ts, top, why, keeps, example: exampleFor(p, ts), faq, related };
}
