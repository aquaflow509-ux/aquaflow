// Checks every table, column and database function the screens refer to against the real schema.
import { execFileSync } from 'node:child_process';
import { modules } from '../../lib/modules';
import { reports } from '../../lib/reports';

const sql = (q: string) => execFileSync('psql', ['-d', 'aquaflow_test', '-tAc', q]).toString().trim().split('\n');
const columns = new Set(sql("select table_name||'.'||column_name from information_schema.columns where table_schema='public'"));
const functions = new Map(sql("select proname||'|'||array_to_string(coalesce(proargnames[1:pronargs],'{}'),',') from pg_proc where pronamespace='public'::regnamespace").map(l => { const [n, a] = l.split('|'); return [n, a.split(',')]; }));
let bad = 0, checked = 0;
const need = (ok: boolean, what: string) => { checked++; if (!ok) { bad++; console.log('MISSING', what); } };
const probe: any = new Proxy({}, { get: () => 'x' });

for (const m of modules) for (const t of m.tabs) {
  const embeds: Record<string, string> = {};
  const select = t.select || '*';
  // walk the PostgREST select string, checking each column against its table
  const stack = [t.table]; let word = '';
  for (const ch of select + ',') {
    if (ch === '(') { const [alias, target] = word.includes(':') ? word.split(':') : ['', word]; const table = target.split('!')[0]; need([...columns].some(c => c.startsWith(table + '.')), `table ${table}`); embeds[alias || table] = table; stack.push(table); word = ''; }
    else if (ch === ',' || ch === ')') { if (word && word !== '*') need(columns.has(`${stack.at(-1)}.${word}`), `${stack.at(-1)}.${word}`); word = ''; if (ch === ')') stack.pop(); }
    else word += ch;
  }
  if (t.order) need(columns.has(`${t.table}.${t.order}`), `order ${t.table}.${t.order}`);
  for (const k of Object.keys(t.match || {})) need(columns.has(`${t.table}.${k}`), `${t.table}.${k}`);
  for (const [path] of t.columns) if (path) {
    const [a, b] = path.split('.');
    need(columns.has(b ? `${embeds[a]}.${b}` : `${t.table}.${a}`), `column ${t.table}: ${path}`);
  }
  for (const a of [t.create, ...(t.actions || [])]) {
    if (!a) continue;
    const values = Object.fromEntries((a.fields || []).map(f => [f.name, 'x']));
    if (a.rpc) {
      const names = Object.keys(a.args!(values, probe, { company: probe, requestId: 'x' } as any));
      need(functions.has(a.rpc) && names.every(n => functions.get(a.rpc!)!.includes(n)), `function ${a.rpc}(${names})`);
    }
    const table = a.insert || a.update;
    if (table) for (const f of a.fields!) need(columns.has(`${table}.${f.name}`), `field ${table}.${f.name}`);
    for (const f of (a.fields || []).flatMap(f => f.fields || [f])) if (f.options && !Array.isArray(f.options)) {
      const o = f.options;
      for (const c of [o.label, o.value || 'id', ...Object.keys(o.match || {})]) need(columns.has(`${o.table}.${c}`), `lookup ${o.table}.${c}`);
    }
  }
}
const src = execFileSync('psql', ['-d', 'aquaflow_test', '-tAc', "select prosrc from pg_proc where proname='report'"]).toString();
for (const [name] of reports) need(src.includes(`('${name}'`), `report ${name}`);
console.log(`${checked} references checked, ${bad} missing`);
process.exit(bad ? 1 : 0);
