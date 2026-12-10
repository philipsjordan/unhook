// Runs every link case in Sources/UnhookCore/Resources/cases.json through the TypeScript cleaner, the same way
// `swift test` runs them through the Swift one. `npm test` from site/.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { Cleaner, type Rules } from './cleaner.ts';

const res = new URL('../../../Sources/UnhookCore/Resources/', import.meta.url);
const rules = JSON.parse(readFileSync(new URL('rules.json', res), 'utf8')) as Rules;
const cases = JSON.parse(readFileSync(new URL('cases.json', res), 'utf8')) as {
  links: { name: string; input: string; expected?: string; unchanged?: boolean; removed?: number }[];
};
const cleaner = new Cleaner(rules);

test('cases.json has link cases', () => {
  assert.ok(cases.links.length > 50);
});

for (const c of cases.links) {
  test(c.name, () => {
    assert.notEqual(c.expected !== undefined, c.unchanged === true, "a case needs either 'expected' or 'unchanged: true'");
    const got = cleaner.cleanClipboardText(c.input);
    assert.equal(got?.url, c.expected, c.input);
    if (c.removed !== undefined) assert.equal(got?.removed, c.removed, `tracker count for ${c.input}`);
  });
}

test('dissect reports what it removed and kept', () => {
  const d = cleaner.dissect('https://www.youtube.com/watch?v=abc&si=Xy12&t=42&utm_source=x')!;
  assert.equal(d.url, 'https://www.youtube.com/watch?v=abc&t=42');
  assert.deepEqual(d.removedParams.map((p) => [p.name, p.by]), [['si', 'youtube'], ['utm_source', 'global']]);
  assert.deepEqual(d.keptParams.map((p) => p.name), ['v', 't']);
  assert.equal(d.host, 'youtube.com');
});

test('dissect lists redirect hops', () => {
  const d = cleaner.dissect('https://eur02.safelinks.protection.outlook.com/?url=https%3A%2F%2Fwww.example.com%2Fa%3Futm_source%3Dx&data=1')!;
  assert.equal(d.url, 'https://www.example.com/a');
  assert.deepEqual(d.hops.map((h) => h.id), ['outlook-safelinks']);
  assert.equal(d.removed, 2);
});

test('trackers.json explains every rule', () => {
  const t = JSON.parse(readFileSync(new URL('trackers.json', res), 'utf8'));
  const missing: string[] = [];
  for (const n of rules.global.params) if (!t.global[n]) missing.push(`global ${n}`);
  for (const n of rules.global.prefixes) if (!t.prefixes[n]) missing.push(`prefix ${n}`);
  for (const s of rules.sites) {
    for (const n of [...(s.params ?? []), ...(s.prefixes ?? [])]) if (!t.sites[s.id]?.[n]) missing.push(`${s.id} ${n}`);
    if (s.pathRewrite && !t.pathRewrites[s.id]) missing.push(`${s.id} path`);
  }
  for (const r of rules.redirects) if (!t.redirects[r.id]) missing.push(`redirect ${r.id}`);
  assert.deepEqual(missing, []);
});
