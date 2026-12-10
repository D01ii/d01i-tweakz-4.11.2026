process.env.TEST_DB_NAME = process.env.TEST_DB_NAME || 'migrations';
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const MIGRATIONS_DIR = path.resolve(__dirname, '../migrations');

let t;
before(async () => {
  const h = await import('./helpers.js');
  t = await h.setupTestApp(); // czysta baza + migracje
});
after(async () => { await t.close(); });

test('migrator jest idempotentny - ponowne uruchomienie nie wykonuje migracji ponownie', async () => {
  const { migrate } = await import('../src/db/migrate.js');
  await migrate({ log: () => {} }); // drugi raz
  const applied = await t.query(`SELECT count(*)::int AS n FROM schema_migrations`);
  assert.equal(applied.rows[0].n, 2, 'obie migracje sa w schema_migrations dokładnie raz');
});

test('nieudana migracja nie zostawia wpisu ani czesciowych zmian (jedna transakcja)', async () => {
  const bad = path.join(MIGRATIONS_DIR, '9999_audit_bad.sql');
  fs.writeFileSync(bad, 'CREATE TABLE audit_bad_should_not_exist (id int);\nINSERT INTO nonexistent_table VALUES (1);\n');
  try {
    const { migrate } = await import('../src/db/migrate.js');
    await assert.rejects(() => migrate({ log: () => {} }), /9999_audit_bad/);
    const entry = await t.query(`SELECT count(*)::int AS n FROM schema_migrations WHERE name='9999_audit_bad.sql'`);
    assert.equal(entry.rows[0].n, 0, 'brak wpisu w schema_migrations po bledzie');
    const tbl = await t.query(`SELECT count(*)::int AS n FROM information_schema.tables WHERE table_name='audit_bad_should_not_exist'`);
    assert.equal(tbl.rows[0].n, 0, 'brak czesciowo zastosowanej tabeli (rollback dziala)');
  } finally {
    fs.rmSync(bad, { force: true });
  }
});

test('rownolegle uruchomienie migratora nie duplikuje migracji (advisory lock)', async () => {
  const { migrate } = await import('../src/db/migrate.js');
  await Promise.all([migrate({ log: () => {} }), migrate({ log: () => {} }), migrate({ log: () => {} })]);
  const applied = await t.query(`SELECT name, count(*)::int AS n FROM schema_migrations GROUP BY name HAVING count(*) > 1`);
  assert.equal(applied.rows.length, 0, 'żadna migracja nie zostala zapisana dwa razy');
});

test('R4: prawdziwa wspolbieznosc migratora - cztery niezalezne procesy na CZYSTEJ bazie', async () => {
  // Osobna, czysta baza bez schema_migrations (nie ta z before()).
  const { execFileSync, spawn } = await import('node:child_process');
  const { Pool } = await import('pg');
  // Uzywaj tego samego transportu co testowa baza CI (TCP albo lokalny socket).
  // Nie zakladaj stalej sciezki /tmp/d01i-pgdata, ktorej nie ma na GitHub-hosted runnerach.
  const sourceUrl = process.env.TEST_DATABASE_URL || process.env.DATABASE_URL || 'postgresql://postgres@/postgres?host=/tmp/d01i-pgdata';
  const adminUrl = new URL(sourceUrl);
  adminUrl.pathname = '/postgres';
  const raceDbName = `d01i_test_migrace_${process.pid}_${Date.now()}`;
  const raceUrl = new URL(sourceUrl);
  raceUrl.pathname = `/${raceDbName}`;
  const raceDb = raceUrl.toString();

  const admin = new Pool({ connectionString: adminUrl.toString() });
  await admin.query(`CREATE DATABASE "${raceDbName}"`);
  await admin.end();

  // 4 niezalezne procesy jednoczesnie migruja pusta baze
  const childEnv = {
    ...process.env,
    DATABASE_URL: raceDb,
    SECURITY_PEPPER: 'x',
    SECRET_ENC_KEY: 'a'.repeat(64),
    ALLOW_EPHEMERAL_KEYS: 'true',
  };
  delete childEnv.TEST_DATABASE_URL;
  const procs = Array.from({ length: 4 }, () =>
    spawn(process.execPath, ['test/migrator-race-child.mjs'], {
      cwd: new URL('..', import.meta.url).pathname,
      env: childEnv,
      stdio: 'pipe',
    })
  );
  const results = await Promise.all(procs.map((pr) => new Promise((resolve) => {
    let out = '';
    pr.stdout.on('data', (d) => (out += d));
    pr.stderr.on('data', (d) => (out += d));
    pr.on('close', (code) => resolve({ code, out }));
  })));
  for (const r of results) assert.equal(r.code, 0, `proces migratora zakonczyl sie bledem: ${r.out.slice(-300)}`);

  const check = new Pool({ connectionString: raceDb });
  try {
    const names = await check.query('SELECT name, count(*)::int AS n FROM schema_migrations GROUP BY name HAVING count(*) > 1');
    assert.equal(names.rows.length, 0, 'kazda migracja w schema_migrations dokladnie raz');
    const total = await check.query('SELECT count(*)::int AS n FROM schema_migrations');
    assert.equal(total.rows[0].n, 2, 'wszystkie migracje zastosowane');
    const tables = await check.query(`SELECT count(*)::int AS n FROM information_schema.tables WHERE table_schema='public'`);
    assert.ok(tables.rows[0].n >= 8, 'schemat kompletny');
    const constr = await check.query(`SELECT count(*)::int AS n FROM information_schema.table_constraints WHERE constraint_name='licenses_max_devices_check'`);
    assert.equal(constr.rows[0].n, 1, 'migracja 0002 zastosowana (CHECK max_devices<=2)');
  } finally {
    await check.end();
    const cleanup = new Pool({ connectionString: adminUrl.toString() });
    try { await cleanup.query(`DROP DATABASE IF EXISTS "${raceDbName}"`); } finally { await cleanup.end(); }
  }
});
