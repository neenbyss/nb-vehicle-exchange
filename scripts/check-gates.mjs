// Runs the static Definition of Done gates (G1–G11) over the resource. Usage: node scripts/check-gates.mjs
import { readFile, readdir, stat } from 'node:fs/promises';
import { existsSync } from 'node:fs';

const skip = new Set(['node_modules', 'releases', 'test-results', 'odd', 'tests', 'scripts', 'tools', 'dist']);
async function walk(dir) {
  let out = [];
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    if (entry.name.startsWith('.') || skip.has(entry.name)) continue;
    const path = dir === '.' ? entry.name : `${dir}/${entry.name}`;
    if (entry.isDirectory()) out = out.concat(await walk(path));
    else out.push(path);
  }
  return out;
}
const files = await walk('.');
const lua = files.filter((f) => f.endsWith('.lua'));
const uiSrc = files.filter((f) => f.startsWith('ui/src/') && /\.(tsx?|jsx?)$/.test(f) && !f.startsWith('ui/src/dev/'));
const read = (f) => readFile(f, 'utf8');
const results = [];
const gate = (name, hits, note = '') => {
  results.push({ name, ok: hits.length === 0, hits, note });
};

const scan = async (list, re, filter) => {
  const hits = [];
  for (const f of list) {
    const lines = (await read(f)).split('\n');
    lines.forEach((line, i) => {
      const code = f.endsWith('.lua') ? line.replace(/--.*$/, '') : line;
      if (re.test(code) && (!filter || filter(line, f, code))) hits.push(`${f}:${i + 1}  ${line.trim().slice(0, 140)}`);
    });
  }
  return hits;
};
// Words with a space or capital letter are real copy; lowercase identifiers are internal enum values.
const looksLikeCopy = (value) => /\s/.test(value) || /[A-ZÁÉÍÓÚÑ¿¡]/.test(value.slice(1));

const manifest = await read('fxmanifest.lua');
gate('G1 dependencies', /dependencies\s*\{[^}]*'ox_lib'[^}]*'oxmysql'/.test(manifest) ? [] : ['fxmanifest.lua missing ox_lib/oxmysql']);
gate('G1 no bridge', await scan(files.filter((f) => /\.(lua|tsx?|json|md)$/.test(f) && !f.endsWith('package-lock.json')), /nb[-_]bridge|it_bridge/i));

const core = lua.filter((f) => /^(client|server|shared)\//.test(f)).concat(uiSrc);
gate('G2 vendor leaks', await scan(core, /QBCore|ESX|qbx_core|es_extended|exports\.ox_inventory|exports\[.ox_inventory.\]|exports\[.qb-target.\]|exports\.ox_target|qb-inventory|qs-inventory|QBCore:|esx:/));

gate('G3 Lua literal text', await scan(
  lua.filter((f) => /^(client|server|shared|custom)\//.test(f)),
  /(lib\.notify|showTextUI|addSuggestion|label\s*=|description\s*=|title\s*=|content\s*=|header\s*=)\s*\(?\s*['"]([A-Za-zÁÉÍÓÚáéíóúñÑ¿¡][^'"]*)['"]/,
  (line) => {
    if (/description\s*=\s*\(/.test(line)) return false;
    const m = line.match(/(?:label|description|title|content|header)\s*=\s*['"]([^'"]+)['"]/);
    return !m || looksLikeCopy(m[1]);
  },
));
const BRAND_NAMES = /NEENBYSS|KAMERR x NEENBYSS|neenOS/;
gate('G3 NUI literal text', await scan(uiSrc, /placeholder="|aria-label="|title="|Intl\.[A-Za-z]+\(\s*['"]/, (line) => !BRAND_NAMES.test(line) && !/aria-label="(preview|x|y|z)"/.test(line) && !/title=""/.test(line)));
gate('G3 config bilingual', await scan(lua.filter((f) => f.startsWith('config/')), /\{\s*en\s*=|\bes\s*=\s*['"][A-Za-zÁÉÍÓÚ]/));

gate('G5 secrets outside server config', await scan(lua.filter((f) => /^(config|shared|custom|client)\//.test(f) && f !== 'config/server.lua'), /discord(app)?\.com\/api\/webhooks|webhook\s*=|api_?key|token\s*=|secret/i));
const filesBlock = manifest.match(/files\s*\{([\s\S]*?)\}/)?.[1] || '';
gate('G6 manifest files', /sql|server\/|config\/server|ui\/src|node_modules/.test(filesBlock) ? ['files block leaks private paths'] : []);
gate('G6 ui_page', /ui_page 'ui\/dist\/index\.html'/.test(manifest) ? [] : ['ui_page missing']);

const serverFiles = lua.filter((f) => f.startsWith('server/'));
const netEvents = [];
for (const f of serverFiles) {
  const text = await read(f);
  for (const m of text.matchAll(/RegisterNetEvent\(\s*['"]([^'"]+)['"]/g)) {
    if (!m[1].startsWith('nb-vehicle-exchange:server:')) netEvents.push(`${f}: RegisterNetEvent ${m[1]}`);
  }
}
gate('G7 net event naming', netEvents);
gate('G7 uppercase error codes', await scan(lua.filter((f) => /^(server|shared|client)\//.test(f)), /error\s*=\s*['"][A-Z][A-Z0-9_]+['"]|\bfail\s*\(\s*['"][A-Z][A-Z0-9_]+['"]/));
gate('G7 no SELECT *', await scan(serverFiles, /select\s+\*/i));
gate('G7 no legacy MySQL', await scan(serverFiles, /MySQL\.(Sync|Async)/));
gate('G7 no framework table alter', await scan(lua.concat(files.filter((f) => f === 'sql/install.sql')), /alter table (users|players|owned_vehicles|player_vehicles)/i));

const clientFiles = lua.filter((f) => f.startsWith('client/'));
gate('G8 model load loops', await scan(clientFiles, /while not Has(Model|AnimDict|NamedPtfxAsset)Loaded/));
gate('G9 Wait(0) review', await scan(clientFiles, /Wait\(0\)/), 'each inside a focus or input-reading loop');
// Wait(0) is only accepted inside the focus loop (nui.lua) and the placement input loop (creator.lua).
{
  const g9 = results.find((r) => r.name.startsWith('G9 Wait(0)'));
  if (g9) g9.ok = g9.hits.every((hit) => /client\/modules\/(nui|creator)\.lua/.test(hit));
}
gate('G10 string-built SQL', await scan(lua.filter((f) => f.startsWith('server/db/')), /['"]\s*\.\.\s*[a-zA-Z_]+\s*\.\.\s*['"]/, (line) => !/LIKE \?/.test(line)));
gate('G11 mock in dist', existsSync('ui/dist') ? await scan((await walk('ui/dist')), /mockRequest|__NB_MOCK__|previewView/) : []);
gate('G11 backdrop-filter / window dialogs', await scan(uiSrc, /backdrop-filter|window\.(alert|confirm|prompt)/));
gate('G11 UI imports locale files', await scan(uiSrc, /locales\/|\.json['"]/));

let failed = 0;
for (const r of results) {
  if (!r.ok) failed++;
  console.log(`${r.ok ? 'PASS' : 'FAIL'}  ${r.name}${r.hits.length ? ` (${r.hits.length})` : ''}`);
  for (const hit of r.hits.slice(0, 8)) console.log(`      ${hit}`);
}
console.log(failed === 0 ? 'all static gates pass' : `${failed} gate(s) need review`);
process.exit(failed ? 1 : 0);
