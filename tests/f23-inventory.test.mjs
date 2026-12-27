import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, statSync } from 'node:fs';
const root = new URL('../', import.meta.url);
const inventory = JSON.parse(readFileSync(new URL('docs/F23/inventario.json', root), 'utf8'));
const { modules, files, counts } = inventory;
const assertFile = (path) => {
  assert.match(path, /^(?!\/)(?!.*(?:^|\/)\.\.(?:\/|$))[^\\]+$/);
  assert.ok(statSync(new URL(path.replaceAll('[', '%5B').replaceAll(']', '%5D'), root)).isFile(), path);
};

test('F23 snapshot accounts for modules 01–32 and all cited files', () => {
  assert.equal(inventory.schemaVersion, 1);
  assert.match(inventory.baselineCommit, /^[a-f0-9]{40}$/);
  assert.deepEqual(modules.map(m => m.id), Array.from({ length: 32 }, (_, i) => String(i + 1).padStart(2, '0')));
  for (const m of modules) {
    assert.ok(m.name && m.phase && m.scope);
    assert.ok(m.migrations.length && m.sqlTests.length && m.docs.length, m.id);
    assert.equal(m.surface.length === 0, m.scope.startsWith('backend_'), m.id);
    for (const p of [...m.surface, ...m.migrations, ...m.sqlTests, ...m.docs]) assertFile(p);
    for (const p of m.migrations) assert.ok(files.migrations.includes(p), p);
    for (const p of m.sqlTests) assert.ok(files.sqlFiles.includes(p), p);
  }
  assert.deepEqual(modules.filter(m => m.scope.startsWith('backend_')).map(m => m.id), ['28', '29']);
  assert.deepEqual(modules.filter(m => m.scope === 'simulacion').map(m => m.id), ['18', '19', '23']);
});

test('F23 baseline lists unique catalog files and migration sequence', () => {
  for (const [kind, paths] of Object.entries(files)) {
    assert.equal(new Set(paths).size, paths.length, kind);
    if (Object.hasOwn(counts, kind)) assert.equal(paths.length, counts[kind], kind);
    for (const p of paths) assertFile(p);
  }
  assert.deepEqual(files.migrations.map(p => Number(p.match(/^supabase\/migrations\/20261220(\d{4})_/)[1])),
    Array.from({ length: 97 }, (_, i) => i + 1));
  for (const p of files.pages) assert.ok(modules.some(m => m.surface.includes(p)), p);
});
