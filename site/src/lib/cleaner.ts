// Unhook's link cleaner in TypeScript: a port of Sources/UnhookCore/URLCleaner.swift that reads the same rules.json
// and passes the same cases.json. Pure: no DOM, no network, no imports, so the website and the Raycast extension can
// both use it. Unlike the Swift version it also reports what it removed and kept, piece by piece.
//
// Links are split by hand instead of going through `new URL()`, which would re-encode them: like the Swift
// URLComponents code, every part we keep stays exactly as it was typed, in the same order.

export interface Rules {
  version: number;
  stripTextFragments?: boolean;
  global: { params: string[]; prefixes: string[] };
  sites: Site[];
  redirects: Redirect[];
}

export interface Site {
  id: string;
  domains?: string[];
  hostPattern?: string;
  params?: string[];
  prefixes?: string[];
  pathRewrite?: { pattern: string; replacement: string };
}

export interface Redirect {
  id: string;
  domains?: string[];
  hostPattern?: string;
  paths?: string[];
  pathPrefixes?: string[];
  params: string[];
  valuePrefix?: string;
  encoding?: string;
}

/** A query parameter as it appears in the link. */
export interface Param {
  /** Decoded, lowercased: the name the rules match on. */
  name: string;
  /** Exactly as in the link, e.g. "utm_source=newsletter". */
  raw: string;
  /** Decoded value (or the raw value if it doesn't decode). */
  value: string;
}

export interface RemovedParam extends Param {
  /** The rule that removed it: "global", or the site id ("youtube"). */
  by: string;
}

export interface Hop {
  /** Redirect rule id, e.g. "outlook-safelinks". */
  id: string;
  /** The wrapper link this hop unwrapped. */
  from: string;
  /** Where it pointed. */
  to: string;
}

export interface Dissection {
  /** The link as given (trimmed). */
  input: string;
  /** The clean link. */
  url: string;
  /** Trackers removed: one per parameter, redirect wrapper, rewritten path or text fragment. */
  removed: number;
  /** Redirect wrappers, outermost first. */
  hops: Hop[];
  /** The link after unwrapping, before anything else was removed. */
  target: string;
  /** Host of the clean link, without "www.". */
  host: string;
  /** Site rules that applied (ids). */
  sites: string[];
  removedParams: RemovedParam[];
  keptParams: Param[];
  /** A path shortened by a site rule (Amazon's product slug and ref). */
  pathRewrite?: { site: string; from: string; to: string };
  /** A removed text fragment, e.g. ":~:text=hello". */
  textFragment?: string;
}

interface Parts {
  scheme: string;
  authority: string; // as written: userinfo, host, port
  host: string; // lowercased
  path: string;
  query?: string;
  fragment?: string;
}

const PARTS = /^([a-zA-Z][a-zA-Z0-9+.-]*):\/\/([^/?#]*)([^?#]*)(?:\?([^#]*))?(?:#(.*))?$/;
// What URLComponents accepts: unreserved, reserved and percent signs. Anything else (spaces, quotes, <>, {}, |, ^,
// backtick, backslash, non-ASCII) makes it reject the string, and so do we.
const ALLOWED = /^[A-Za-z0-9\-._~:/?#[\]@!$&'()*+,;=%]*$/;

function split(link: string): Parts | null {
  if (!ALLOWED.test(link)) return null;
  const m = PARTS.exec(link);
  if (!m) return null;
  const authority = m[2];
  const hostPort = authority.slice(authority.lastIndexOf('@') + 1);
  const host = (hostPort.startsWith('[') ? hostPort.slice(0, hostPort.indexOf(']') + 1) : hostPort.split(':')[0]).toLowerCase();
  return { scheme: m[1], authority, host, path: m[3], query: m[4], fragment: m[5] };
}

function join(p: Parts): string {
  let s = `${p.scheme}://${p.authority}${p.path}`;
  if (p.query !== undefined) s += `?${p.query}`;
  if (p.fragment !== undefined) s += `#${p.fragment}`;
  return s;
}

/** Percent-decoding that fails like Swift's removingPercentEncoding (null) instead of throwing. */
function decode(s: string): string | null {
  try {
    return decodeURIComponent(s);
  } catch {
    return null;
  }
}

function isHTTP(s: string): boolean {
  const l = s.toLowerCase();
  return l.startsWith('http://') || l.startsWith('https://');
}

class HostMatcher {
  private domains: string[];
  private pattern?: RegExp;
  constructor(domains?: string[], pattern?: string) {
    this.domains = (domains ?? []).map((d) => d.toLowerCase());
    this.pattern = pattern ? new RegExp(pattern) : undefined;
  }
  matches(host: string): boolean {
    if (this.domains.some((d) => host === d || host.endsWith('.' + d))) return true;
    return this.pattern ? this.pattern.test(host) : false;
  }
}

interface CompiledSite {
  id: string;
  host: HostMatcher;
  params: Set<string>;
  prefixes: string[];
  pathRewrite?: { re: RegExp; template: string };
}

interface CompiledRedirect {
  id: string;
  host: HostMatcher;
  paths: Set<string>;
  pathPrefixes: string[];
  params: string[];
  valuePrefix?: string;
  base64: boolean;
}

function decodeBase64URL(v: string): string | null {
  let b = v.replace(/-/g, '+').replace(/_/g, '/');
  b += '='.repeat((4 - (b.length % 4)) % 4);
  try {
    const bin = atob(b);
    const bytes = Uint8Array.from(bin, (c) => c.charCodeAt(0));
    return new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  } catch {
    return null;
  }
}

export class Cleaner {
  readonly rules: Rules;
  private globalParams: Set<string>;
  private globalPrefixes: string[];
  private sites: CompiledSite[];
  private redirects: CompiledRedirect[];

  constructor(rules: Rules) {
    this.rules = rules;
    this.globalParams = new Set(rules.global.params.map((p) => p.toLowerCase()));
    this.globalPrefixes = rules.global.prefixes.map((p) => p.toLowerCase());
    this.sites = rules.sites.map((s) => ({
      id: s.id,
      host: new HostMatcher(s.domains, s.hostPattern),
      params: new Set((s.params ?? []).map((p) => p.toLowerCase())),
      prefixes: (s.prefixes ?? []).map((p) => p.toLowerCase()),
      pathRewrite: s.pathRewrite ? { re: new RegExp(s.pathRewrite.pattern), template: s.pathRewrite.replacement } : undefined,
    }));
    this.redirects = rules.redirects.map((r) => ({
      id: r.id,
      host: new HostMatcher(r.domains, r.hostPattern),
      paths: new Set(r.paths ?? []),
      pathPrefixes: r.pathPrefixes ?? [],
      params: r.params.map((p) => p.toLowerCase()),
      valuePrefix: r.valuePrefix,
      base64: r.encoding === 'base64url',
    }));
  }

  /** What the app does with copied text: the clean link if the text is one http(s) link with something to remove,
   * otherwise null (leave the clipboard alone). */
  cleanClipboardText(text: string): { url: string; removed: number } | null {
    const s = text.trim();
    if (!isHTTP(s) || /\s/.test(s)) return null;
    const d = this.dissect(s);
    if (!d || d.url === s || d.removed === 0) return null;
    return { url: d.url, removed: d.removed };
  }

  /** Follows known redirect wrappers to the destination, up to three levels deep. */
  unwrap(link: string): { url: string; hops: Hop[] } {
    let url = link;
    const hops: Hop[] = [];
    for (let i = 0; i < 3; i++) {
      const p = split(url);
      if (!p || !p.host) break;
      const rule = this.redirects.find(
        (r) => r.host.matches(p.host) && ((r.paths.size === 0 && r.pathPrefixes.length === 0) || r.paths.has(p.path) || r.pathPrefixes.some((x) => p.path.startsWith(x))),
      );
      if (!rule) break;
      // first value per (raw, lowercased) name, like the Swift dictionary
      const values = new Map<string, string | null>();
      for (const item of (p.query ?? '').split('&')) {
        if (p.query === undefined) break;
        const eq = item.indexOf('=');
        const name = (eq < 0 ? item : item.slice(0, eq)).toLowerCase();
        if (!values.has(name)) values.set(name, eq < 0 ? null : item.slice(eq + 1));
      }
      const raw = rule.params.map((n) => values.get(n)).find((v): v is string => v != null);
      if (raw === undefined) break;
      let v = decode(raw);
      if (v === null) break;
      if (rule.valuePrefix !== undefined) {
        if (!v.startsWith(rule.valuePrefix)) break;
        v = v.slice(rule.valuePrefix.length);
      }
      const target = rule.base64 ? decodeBase64URL(v) : v;
      if (target === null || !isHTTP(target)) break;
      hops.push({ id: rule.id, from: url, to: target });
      url = target;
    }
    return { url, hops };
  }

  /** Cleans a link and says what it removed and kept. Null when it isn't an http(s) URL. */
  dissect(link: string): Dissection | null {
    const input = link.trim();
    const { url: target, hops } = this.unwrap(input);
    const p = split(target);
    if (!p) return null;
    const scheme = p.scheme.toLowerCase();
    if ((scheme !== 'http' && scheme !== 'https') || !p.host) return null;

    let removed = hops.length;
    const active = this.sites.filter((s) => s.host.matches(p.host));
    const removedParams: RemovedParam[] = [];
    const keptParams: Param[] = [];

    if (p.query !== undefined) {
      const kept: string[] = [];
      for (const pair of p.query.split('&')) {
        const eq = pair.indexOf('=');
        const rawName = eq < 0 ? pair : pair.slice(0, eq);
        const rawValue = eq < 0 ? '' : pair.slice(eq + 1);
        const name = (decode(rawName) ?? rawName).toLowerCase();
        const param = { name, raw: pair, value: decode(rawValue.replace(/\+/g, ' ')) ?? rawValue };
        let by: string | undefined;
        if (this.globalParams.has(name) || this.globalPrefixes.some((x) => name.startsWith(x))) by = 'global';
        else by = active.find((s) => s.params.has(name) || s.prefixes.some((x) => name.startsWith(x)))?.id;
        if (by) {
          removed++;
          removedParams.push({ ...param, by });
        } else {
          kept.push(pair);
          if (pair !== '') keptParams.push(param);
        }
      }
      p.query = kept.length ? kept.join('&') : undefined;
    }

    let pathRewrite: Dissection['pathRewrite'];
    for (const site of active) {
      if (!site.pathRewrite) continue;
      const m = site.pathRewrite.re.exec(p.path);
      if (!m) continue;
      const newPath = site.pathRewrite.template.replace(/\$(\d)/g, (_, i) => m[Number(i)] ?? '');
      if (newPath !== p.path) {
        pathRewrite = { site: site.id, from: p.path, to: newPath };
        p.path = newPath;
        removed++;
      }
    }

    let textFragment: string | undefined;
    if ((this.rules.stripTextFragments ?? true) && p.fragment !== undefined) {
      const i = p.fragment.indexOf(':~:');
      if (i >= 0) {
        textFragment = p.fragment.slice(i);
        const rest = p.fragment.slice(0, i);
        p.fragment = rest === '' ? undefined : rest;
        removed++;
      }
    }

    const url = join(p);
    const host = p.host.startsWith('www.') ? p.host.slice(4) : p.host;
    return { input, url, removed, hops, target, host, sites: active.map((s) => s.id), removedParams, keptParams, pathRewrite, textFragment };
  }
}
