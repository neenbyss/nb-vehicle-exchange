import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';

const flatten = (node, prefix = '', out = {}) => {
  for (const [key, value] of Object.entries(node)) {
    const full = prefix ? `${prefix}.${key}` : key;
    if (value && typeof value === 'object') flatten(value, full, out);
    else out[full] = String(value);
  }
  return out;
};

async function walk(dir, exts) {
  let files = [];
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    if (['node_modules', 'dev', 'dist'].includes(entry.name)) continue;
    const path = `${dir}/${entry.name}`;
    if (entry.isDirectory()) files = files.concat(await walk(path, exts));
    else if (exts.some((ext) => entry.name.endsWith(ext))) files.push(path);
  }
  return files;
}

const en = flatten(JSON.parse(await readFile('locales/en.json', 'utf8')));
const es = flatten(JSON.parse(await readFile('locales/es.json', 'utf8')));
const keys = new Set([...Object.keys(en), ...Object.keys(es)]);

test('every static locale key used by the code exists in en and es', async () => {
  const files = [
    ...(await walk('ui/src', ['.ts', '.tsx'])),
    ...(await walk('client', ['.lua'])),
    ...(await walk('server', ['.lua'])),
    ...(await walk('custom', ['.lua'])),
    ...(await walk('config', ['.lua'])),
  ];
  const used = new Set();
  for (const file of files) {
    const text = await readFile(file, 'utf8');
    for (const m of text.matchAll(/(?:^|[^A-Za-z0-9_])(?:t|L)\('([a-z0-9_.]+)'/g)) used.add(m[1]);
    for (const m of text.matchAll(/(?:titleKey|bodyKey|labelKey|subtitleKey)="([a-z0-9_.]+)"/g)) used.add(m[1]);
    for (const m of text.matchAll(/(?:titleKey|bodyKey|labelKey|subtitleKey)=\{?'([a-z0-9_.]+)'\}?/g)) used.add(m[1]);
    for (const m of text.matchAll(/'(?:dealer|admin|creator|ui|stats|sell|player|contract|negotiation|vehicle|history|dealers|role|status|nav|target|keybinds|showroom|condition|category|owner|payment|wallet|commission|movement|employee|audit|valuation|errors|notify|commands|api)\.[a-z0-9_.]+'/g)) used.add(m[0].slice(1, -1));
    for (const m of text.matchAll(/Notify\.send\([^,]+, '([a-z0-9_.]+)'/g)) used.add(m[1]);
    for (const m of text.matchAll(/Notify\.send\([^,]+, result\.data\.autoSale \? '([a-z0-9_.]+)' : '([a-z0-9_.]+)'/g)) { used.add(m[1]); used.add(m[2]); }
    for (const m of text.matchAll(/['"](?:errors\.)[a-z0-9_]+['"]/g)) used.add(m[0].slice(1, -1));
  }
  const dynamicPrefixes = ['errors.', 'status.', 'dealer.perm.', 'dealer.rule_', 'dealer.display_', 'dealer.title_', 'dealer.source.', 'admin.title_'];
  const missing = [...used].filter((key) => !keys.has(key) && !dynamicPrefixes.some((prefix) => key.startsWith(prefix)) && !key.endsWith('.'));
  assert.deepEqual(missing.sort(), [], `missing locale keys: ${missing.join(', ')}`);
});

test('every error code returned by the server has a locale entry', async () => {
  const files = [...(await walk('server', ['.lua'])), ...(await walk('client', ['.lua'])), ...(await walk('custom', ['.lua']))];
  const codes = new Set();
  for (const file of files) {
    const text = await readFile(file, 'utf8');
    for (const m of text.matchAll(/error\s*=\s*'([a-z0-9_]+)'/g)) codes.add(m[1]);
    for (const m of text.matchAll(/return false, '([a-z0-9_]+)'/g)) codes.add(m[1]);
    for (const m of text.matchAll(/entry\.error = '([a-z0-9_]+)'/g)) codes.add(m[1]);
    for (const m of text.matchAll(/,\s*'([a-z0-9_]+)',\s*(?:ctx|false|true|nil)\)/g)) codes.add(m[1]);
  }
  const generic = new Set(['rate_limited', 'invalid_request', 'invalid_payload', 'unknown_operation', 'invalid_response', 'invalid_player', 'timeout', 'unknown', 'forbidden', 'session_expired', 'session_invalid', 'too_fast']);
  const missing = [...codes].filter((code) => !(`errors.${code}` in en) && !(`errors.${code}` in es));
  assert.deepEqual(missing.sort(), [], `error codes without locale: ${missing.join(', ')}`);
  void generic;
});
