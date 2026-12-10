// Splits a dissected link into the pieces the page animates: kept text, removed text (selected, then deleted) and
// added text (a rewritten path). Joined without the removed pieces it reads as the clean link.
import type { Dissection } from './cleaner.ts';

export interface Segment {
  text: string;
  role: 'kept' | 'removed' | 'added';
}

export function segments(d: Dissection): Segment[] {
  const t = d.target;
  const qi = t.indexOf('?');
  const hi = t.indexOf('#');
  const baseEnd = Math.min(qi < 0 ? t.length : qi, hi < 0 ? t.length : hi);
  const base = t.slice(0, baseEnd);
  const query = qi >= 0 && (hi < 0 || qi < hi) ? t.slice(qi + 1, hi < 0 ? t.length : hi) : undefined;
  const fragment = hi >= 0 ? t.slice(hi + 1) : undefined;
  const out: Segment[] = [];

  // base, with a shortened path split into what goes and what stays
  if (d.pathRewrite) {
    const { from, to } = d.pathRewrite;
    const origin = base.slice(0, base.length - from.length);
    out.push({ text: origin, role: 'kept' });
    const i = from.indexOf(to);
    if (i >= 0) {
      if (i > 0) out.push({ text: from.slice(0, i), role: 'removed' });
      out.push({ text: to, role: 'kept' });
      if (i + to.length < from.length) out.push({ text: from.slice(i + to.length), role: 'removed' });
    } else {
      out.push({ text: from, role: 'removed' }, { text: to, role: 'added' });
    }
  } else {
    out.push({ text: base, role: 'kept' });
  }

  if (query !== undefined) {
    const pending = d.removedParams.map((p) => p.raw);
    const pairs = query.split('&');
    const removed = pairs.map((p) => {
      const i = pending.indexOf(p);
      if (i < 0) return false;
      pending.splice(i, 1);
      return true;
    });
    const anyKept = removed.some((r) => !r);
    let keptBefore = false;
    pairs.forEach((pair, i) => {
      const kept = !removed[i];
      // "?" stays if anything stays; an "&" only between two kept pairs
      const sepKept = i === 0 ? anyKept : kept && keptBefore;
      out.push({ text: i === 0 ? '?' : '&', role: sepKept ? 'kept' : 'removed' });
      if (pair) out.push({ text: pair, role: kept ? 'kept' : 'removed' });
      keptBefore = keptBefore || kept;
    });
  }

  if (fragment !== undefined) {
    if (d.textFragment) {
      const rest = fragment.slice(0, fragment.length - d.textFragment.length);
      out.push({ text: '#' + rest, role: rest ? 'kept' : 'removed' }, { text: d.textFragment, role: 'removed' });
    } else {
      out.push({ text: '#' + fragment, role: 'kept' });
    }
  }

  // merge neighbours with the same role, so a removed "&utm_source=x" selects as one piece
  return out.reduce<Segment[]>((acc, s) => {
    const last = acc[acc.length - 1];
    if (last && last.role === s.role) last.text += s.text;
    else if (s.text) acc.push({ ...s });
    return acc;
  }, []);
}

/** The clean link as the segments spell it (should equal the dissection's url). */
export const joinClean = (segs: Segment[]) => segs.filter((s) => s.role !== 'removed').map((s) => s.text).join('');

/** A piece of the link for the removal animation: like a Segment, but every tracker stays its own piece and knows
 * which finding (row in the breakdown) it belongs to. Order of findings: redirect hops, the path, the parameters
 * in link order, the text fragment (see findings() in explain.ts). */
export interface Piece extends Segment {
  finding?: number;
}

export function pieces(d: Dissection): Piece[] {
  const t = d.target;
  const qi = t.indexOf('?');
  const hi = t.indexOf('#');
  const baseEnd = Math.min(qi < 0 ? t.length : qi, hi < 0 ? t.length : hi);
  const base = t.slice(0, baseEnd);
  const query = qi >= 0 && (hi < 0 || qi < hi) ? t.slice(qi + 1, hi < 0 ? t.length : hi) : undefined;
  const fragment = hi >= 0 ? t.slice(hi + 1) : undefined;
  const out: Piece[] = [];
  let next = d.hops.length; // the first finding after the redirect hops

  if (d.pathRewrite) {
    const { from, to } = d.pathRewrite;
    const f = next++;
    out.push({ text: base.slice(0, base.length - from.length), role: 'kept' });
    const i = from.indexOf(to);
    if (i >= 0) {
      if (i > 0) out.push({ text: from.slice(0, i), role: 'removed', finding: f });
      out.push({ text: to, role: 'kept' });
      if (i + to.length < from.length) out.push({ text: from.slice(i + to.length), role: 'removed', finding: f });
    } else {
      out.push({ text: from, role: 'removed', finding: f }, { text: to, role: 'added' });
    }
  } else {
    out.push({ text: base, role: 'kept' });
  }

  if (query !== undefined) {
    const pending = d.removedParams.map((p) => p.raw);
    const pairs = query.split('&');
    const removed = pairs.map((p) => {
      const i = pending.indexOf(p);
      if (i < 0) return false;
      pending.splice(i, 1);
      return true;
    });
    const anyKept = removed.some((r) => !r);
    const idx: (number | undefined)[] = removed.map((r) => (r ? next++ : undefined));
    let keptBefore = false;
    let lastRemoved: number | undefined;
    pairs.forEach((pair, i) => {
      const kept = !removed[i];
      const sepKept = i === 0 ? anyKept : kept && keptBefore;
      // a removed "?" or "&" goes with its own parameter, or with the one before it if that one stays
      const sepFinding = sepKept ? undefined : idx[i] ?? lastRemoved;
      out.push({ text: i === 0 ? '?' : '&', role: sepKept ? 'kept' : 'removed', finding: sepFinding });
      if (pair) out.push({ text: pair, role: kept ? 'kept' : 'removed', finding: idx[i] });
      keptBefore = keptBefore || kept;
      if (!kept) lastRemoved = idx[i];
    });
  }

  if (fragment !== undefined) {
    if (d.textFragment) {
      const f = next++;
      const rest = fragment.slice(0, fragment.length - d.textFragment.length);
      out.push({ text: '#' + rest, role: rest ? 'kept' : 'removed', finding: rest ? undefined : f }, { text: d.textFragment, role: 'removed', finding: f });
    } else {
      out.push({ text: '#' + fragment, role: 'kept' });
    }
  }

  // merge neighbours that animate together (same role and same finding)
  return out.reduce<Piece[]>((acc, s) => {
    const last = acc[acc.length - 1];
    if (last && last.role === s.role && last.finding === s.finding) last.text += s.text;
    else if (s.text) acc.push({ ...s });
    return acc;
  }, []);
}
