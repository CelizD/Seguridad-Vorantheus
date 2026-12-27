import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
const root = new URL('../', import.meta.url);
const read = p => readFileSync(new URL(p.replaceAll('[', '%5B').replaceAll(']', '%5D'), root), 'utf8');
const list = dir => readdirSync(new URL(dir + '/', root), { recursive: true })
  .map(p => dir + '/' + p.replaceAll('\\', '/')).sort();
const migrations = list('supabase/migrations').filter(p => p.endsWith('.sql'));
const sqlTests = list('tests/sql').filter(p => p.endsWith('.sql'));
const pg = read('scripts/test-db.sh'), local = read('scripts/test-db-local.mjs');
const extract = s => [...s.matchAll(/(?:supabase\/migrations|tests\/sql)\/[a-z0-9_]+\.sql/g)].map(m => m[0]);
const unique = xs => [...new Set(xs)].sort();

test('all migrations and SQL tests are registered, including real concurrency fixtures', () => {
  const pgEntries = extract(pg), localEntries = extract(local);
  for (const entries of [pgEntries, localEntries]) {
    assert.deepEqual(entries.filter(p => p.startsWith('supabase/migrations/')), migrations);
    assert.deepEqual(unique(entries.filter(p => p.startsWith('tests/sql/'))),
      sqlTests.filter(p => !p.endsWith('_fixture.sql')));
    assert.equal(entries[0], 'tests/sql/bootstrap.sql');
  }
  const scripts = list('scripts').filter(p => /^scripts\/test-db-.*\.sh$/.test(p));
  for (const script of scripts) assert.ok(pg.includes('bash ' + script), script);
  for (const fixture of sqlTests.filter(p => p.endsWith('_fixture.sql'))) {
    assert.ok(scripts.some(p => read(p).includes(fixture)), fixture);
  }
  for (const runner of [pg, local]) assert.ok(runner.includes('supabase/checks/verify-schema.sql'));
});

test('every application table and literal RPC name is listed in the final schema check', () => {
  const schema = read('supabase/checks/verify-schema.sql');
  const tables = [], functions = [];
  for (const path of migrations) {
    const sql = read(path);
    for (const m of sql.matchAll(/\bcreate\s+table\s+(?:if\s+not\s+exists\s+)?((?:public|sv_private)\.[a-z_]\w*)\b/gi)) tables.push(m[1]);
    for (const m of sql.matchAll(/\bcreate\s+(?:or\s+replace\s+)?function\s+(public\.[a-z_]\w*)\s*\(/gi)) functions.push(m[1]);
  }
  const checkedTables = [...schema.matchAll(/^\s*'((?:public|sv_private)\.[a-z_]\w*)',?\s*$/gm)].map(m => m[1]);
  const checkedRPC = [...schema.matchAll(/\('((public\.[a-z_]\w*)\([^']*\))',(null|'authenticated'|'service_role')\)/g)];
  assert.deepEqual(unique(checkedTables), unique(tables));
  assert.equal(new Set(checkedRPC.map(m => m[1])).size, checkedRPC.length, 'duplicate signature');
  assert.deepEqual(unique(checkedRPC.map(m => m[2])), unique(functions));
  assert.ok(schema.includes(checkedTables.length + ' as expected_rls_tables'));
  assert.ok(schema.includes(checkedRPC.length + ' as checked_rpc_permissions'));
  const sourceFiles = list('src').filter(p => /\.(?:tsx?|mjs)$/.test(p)).concat([
    'scripts/bootstrap-staff.mjs', 'scripts/configure-patrol-evidence.mjs', 'scripts/provision-organization.mjs', 'scripts/staging-preflight.mjs'
  ]);
  for (const p of sourceFiles) {
    const source = read(p);
    for (const rpc of source.matchAll(/\.rpc\(\s*([^,\n)]+)/g)) {
      const literal = rpc[1].trim().match(/^["']([a-z_]\w*)["']$/);
      assert.ok(literal, 'Nonliteral RPC requires explicit audit: ' + p);
      assert.ok(checkedRPC.some(m => m[2] === 'public.' + literal[1]), p + ': ' + literal[1]);
    }
  }
});
