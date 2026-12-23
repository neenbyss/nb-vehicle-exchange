// Verifies that every service method call resolves to a defined function (service, repository or adapter).
// Usage: node scripts/check-wiring.mjs
import { readFile, readdir } from 'node:fs/promises';

const files = [];
for (const dir of ['server/services', 'server/controllers', 'server/db', 'server/domain', 'server', 'custom/garage/server', 'custom/billing/server', 'custom/hooks', 'custom/framework/server', 'custom/notify']) {
  for (const name of await readdir(dir, { withFileTypes: true })) {
    if (name.isFile() && name.name.endsWith('.lua')) files.push(`${dir}/${name.name}`);
  }
}
const sources = new Map();
for (const file of files) sources.set(file, await readFile(file, 'utf8'));

const defined = new Map();
for (const [file, text] of sources) {
  for (const m of text.matchAll(/function\s+(\w+)[.:](\w+)\s*\(/g)) defined.set(`${m[1]}.${m[2]}`, file);
  for (const m of text.matchAll(/function\s+(\w+)[.:](\w+)\s*=\s*function/g)) defined.set(`${m[1]}.${m[2]}`, file);
  for (const m of text.matchAll(/^(\w+)[.:](\w+)\s*=\s*function/gm)) defined.set(`${m[1]}.${m[2]}`, file);
}

const composition = sources.get('server/composition.lua') || '';
// service variable -> global name, e.g. app.employee = EmployeeService.new({...})
const serviceArgs = new Map();
for (const m of composition.matchAll(/app\.(\w+)\s*=\s*(\w+)\.new\s*\(/g)) {
  const start = m.index + m[0].length;
  let depth = 1;
  let i = start;
  while (i < composition.length && depth > 0) {
    if (composition[i] === '{') depth++;
    else if (composition[i] === '}') depth--;
    i++;
  }
  const body = composition.slice(start, i);
  const args = new Map();
  for (const a of body.matchAll(/(\w+)\s*=\s*([\w.:]+)/g)) args.set(a[1], a[2]);
  serviceArgs.set(m[2], { appKey: m[1], args });
}

const main = sources.get('server/main.lua') || '';
const appToGlobal = new Map();
for (const m of main.matchAll(/^\s{4}(\w+)\s*=\s*(\w+),?$/gm)) appToGlobal.set(m[1], m[2]);

const problems = [];
for (const [file, text] of sources) {
  if (!file.startsWith('server/services/')) continue;
  const ctor = text.match(/function\s+(\w+)\.new\s*\(/);
  if (!ctor) continue;
  const info = serviceArgs.get(ctor[1]);
  if (!info) continue;
  for (const m of text.matchAll(/(\w+)\s*=\s*deps\.(\w+)/g)) {
    const field = m[1];
    const argExpr = info.args.get(m[2]);
    if (!argExpr) continue;
    let global = null;
    if (argExpr.startsWith('app.')) global = (composition.match(new RegExp(`app\\.${argExpr.slice(4)}\\s*=\\s*(\\w+)\\.new`)) || [])[1];
    else if (argExpr.startsWith('deps.')) global = appToGlobal.get(argExpr.slice(5));
    if (!global) continue;
    const re = new RegExp(`self\\.${field}:(\\w+)\\(`, 'g');
    let call;
    while ((call = re.exec(text))) {
      if (!defined.has(`${global}.${call[1]}`)) problems.push(`${file}: self.${field}:${call[1]} -> ${global}.${call[1]} is not defined`);
    }
  }
  for (const m of text.matchAll(/(\w+Repository)\.(\w+)\(/g)) {
    if (!defined.has(`${m[1]}.${m[2]}`)) problems.push(`${file}: ${m[1]}.${m[2]} is not defined`);
  }
}

// Controllers and main: App.<service>:method must exist on the service class.
const appServices = new Map();
for (const [name, info] of serviceArgs) appServices.set(info.appKey, name);
for (const [file, text] of sources) {
  if (!/^server\/(controllers|main|commands|exports)/.test(file)) continue;
  for (const m of text.matchAll(/App\.(\w+):(\w+)\(/g)) {
    const cls = appServices.get(m[1]);
    if (!cls) problems.push(`${file}: App.${m[1]} has no service`);
    else if (!defined.has(`${cls}.${m[2]}`)) problems.push(`${file}: App.${m[1]}:${m[2]} -> ${cls}.${m[2]} is not defined`);
  }
  for (const m of text.matchAll(/App\.db\.(\w+)\.(\w+)\(/g)) {
    const global = appToGlobal.get(m[1]);
    if (!global) problems.push(`${file}: App.db.${m[1]} is not registered in main.lua`);
    else if (!defined.has(`${global}.${m[2]}`)) problems.push(`${file}: App.db.${m[1]}.${m[2]} -> ${global}.${m[2]} is not defined`);
  }
}

// Repositories called through services' db table (services never touch App.db directly; they use deps).
for (const [file, text] of sources) {
  if (!file.startsWith('server/')) continue;
  for (const m of text.matchAll(/\b(Vehicle|Dealer|Employee|Inventory|Negotiation|Contract|Finance|Audit|Operation)Repository\.(\w+)\(/g)) {
    if (!defined.has(`${m[1]}Repository.${m[2]}`)) problems.push(`${file}: ${m[1]}Repository.${m[2]} is not defined`);
  }
}

const unique = [...new Set(problems)];
console.log(unique.length === 0 ? `wiring ok (${defined.size} functions checked)` : unique.join('\n'));
process.exit(unique.length ? 1 : 0);
