import EmbeddedPostgres from 'embedded-postgres';
import pg from 'pg';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import os from 'node:os';

const dbDir = process.argv[2] ?? path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dataDir = path.join(os.tmpdir(), 'culturafit-pgdata');
const PORT = 54329;

fs.rmSync(dataDir, { recursive: true, force: true });
const server = new EmbeddedPostgres({ databaseDir: dataDir, user: 'postgres', password: 'postgres', port: PORT, persistent: false, initdbFlags: ['--encoding=UTF8', '--locale=C'], onLog: () => {}, onError: () => {} });

const lineOf = (sql, pos) => sql.slice(0, pos).split('\n').length;

async function runFile(client, file) {
  const sql = fs.readFileSync(file, 'utf8');
  try {
    await client.query(sql);
    console.log(`  [OK] ${path.basename(file)}`);
  } catch (e) {
    const where = e.position ? ` (línea ${lineOf(sql, Number(e.position))})` : '';
    console.log(`  [FALLO] ${path.basename(file)}${where}: [${e.code}] ${e.message}${e.where ? '\n     where: ' + e.where : ''}`);
    throw e;
  }
}

async function concurrencyTest() {
  const admin = new pg.Client({ port: PORT, user: 'postgres', password: 'postgres', database: 'culturafit', host: 'localhost' });
  await admin.connect();
  const { rows: [ctx] } = await admin.query(`
    SELECT e.id AS empresa, s.id AS sucursal, u.id AS usuario, se.id AS serie_id, se.serie,
           pv.id AS variante, p.id AS producto, mp.id AS metodo,
           (SELECT cantidad FROM stock st JOIN skus k ON k.id = st.sku_id WHERE st.sucursal_id = s.id AND k.codigo = 'CREA-MT-PLAT-400') AS stock
      FROM empresas e
      JOIN sucursales s ON s.empresa_id = e.id AND s.codigo = 'S02'
      JOIN usuarios u ON u.email = 'admin@culturafit.test'
      JOIN series se ON se.sucursal_id = s.id AND se.tipo_comprobante = 'TICKET'
      JOIN producto_variantes pv ON pv.empresa_id = e.id AND pv.codigo = 'MT-PLAT-CREA-400'
      JOIN productos p ON p.id = pv.producto_id
      JOIN metodos_pago mp ON mp.empresa_id = e.id AND mp.codigo = 'EFECTIVO'
     WHERE e.ruc = '20000000001'`);
  console.log(`  stock inicial de creatina en Sucursal 2: ${ctx.stock}`);

  const N = 8;
  const results = await Promise.all(Array.from({ length: N }, async (_, i) => {
    const c = new pg.Client({ port: PORT, user: 'postgres', password: 'postgres', database: 'culturafit', host: 'localhost' });
    await c.connect();
    try {
      await c.query('BEGIN');
      const { rows: [v] } = await c.query(
        `INSERT INTO ventas (empresa_id, sucursal_id, usuario_id, tipo_comprobante, serie_id, serie, numero, es_offline,
                             op_gravadas, igv, total)
         VALUES ($1, $2, $3, 'TICKET', $4, $5, $6, false, 100.85, 18.15, 119.00) RETURNING id`,
        [ctx.empresa, ctx.sucursal, ctx.usuario, ctx.serie_id, ctx.serie, 1000 + i]);
      await c.query(
        `INSERT INTO venta_detalles (empresa_id, venta_id, item, variante_id, producto_id, descripcion, cantidad,
                                     precio_unitario, valor_unitario, valor_venta, igv, total)
         VALUES ($1, $2, 1, $3, $4, 'Creatina', 1, 119.00, 100.847458, 100.85, 18.15, 119.00)`,
        [ctx.empresa, v.id, ctx.variante, ctx.producto]);
      await c.query(
        `INSERT INTO venta_pagos (empresa_id, venta_id, sucursal_id, metodo_pago_id, monto, usuario_id)
         VALUES ($1, $2, $3, $4, 119.00, $5)`,
        [ctx.empresa, v.id, ctx.sucursal, ctx.metodo, ctx.usuario]);
      await c.query('SELECT fn_confirmar_venta($1)', [v.id]);
      await c.query('SELECT pg_sleep(0.15)');
      await c.query('COMMIT');
      return 'ok';
    } catch (e) {
      await c.query('ROLLBACK');
      return e.code;
    } finally {
      await c.end();
    }
  }));

  const ok = results.filter(r => r === 'ok').length;
  const sinStock = results.filter(r => r === 'CF002').length;
  const { rows: [fin] } = await admin.query(`
    SELECT st.cantidad,
           (SELECT sum(m.cantidad) FROM movimientos_stock m WHERE m.sucursal_id = st.sucursal_id AND m.sku_id = st.sku_id) AS kardex
      FROM stock st JOIN skus k ON k.id = st.sku_id
     WHERE st.sucursal_id = $1 AND k.codigo = 'CREA-MT-PLAT-400'`, [ctx.sucursal]);
  await admin.end();
  console.log(`  ${N} ventas concurrentes del mismo SKU -> confirmadas: ${ok}, rechazadas CF002: ${sinStock}, otros: ${N - ok - sinStock}`);
  console.log(`  stock final: ${fin.cantidad} | suma Kardex: ${fin.kardex}`);
  const pass = ok === Number(ctx.stock) && sinStock === N - ok && Number(fin.cantidad) === 0 && Number(fin.kardex) === 0;
  console.log(pass ? '  [OK] concurrencia: nunca se vende de más' : '  [FALLO] concurrencia: resultado inesperado');
  return pass;
}

let exitCode = 0;
try {
  await server.initialise();
  await server.start();
  await server.createDatabase('culturafit');
  const client = new pg.Client({ port: PORT, user: 'postgres', password: 'postgres', database: 'culturafit', host: 'localhost' });
  client.on('error', () => {});
  await client.connect();
  await client.query("SET client_encoding = 'UTF8'");
  const { rows: [{ version }] } = await client.query('SELECT version()');
  console.log(version);
  const notices = [];
  client.on('notice', n => notices.push(n.message));

  console.log('Migraciones:');
  for (const f of fs.readdirSync(path.join(dbDir, 'migrations')).filter(f => f.endsWith('.sql')).sort()) {
    await runFile(client, path.join(dbDir, 'migrations', f));
  }
  console.log('Seeds:');
  for (const f of fs.readdirSync(path.join(dbDir, 'seeds')).filter(f => f.endsWith('.sql')).sort()) {
    await runFile(client, path.join(dbDir, 'seeds', f));
  }
  console.log('Re-ejecución de seeds (idempotencia):');
  for (const f of fs.readdirSync(path.join(dbDir, 'seeds')).filter(f => f.endsWith('.sql')).sort()) {
    await runFile(client, path.join(dbDir, 'seeds', f));
  }
  notices.length = 0;
  console.log('Prueba de humo:');
  try {
    await runFile(client, path.join(dbDir, 'tests', 'smoke_test.sql'));
  } finally {
    for (const n of notices) console.log('    ' + n);
  }
  const { rows: [stats] } = await client.query(`
    SELECT (SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE') AS tablas,
           (SELECT count(*) FROM information_schema.views WHERE table_schema = 'public') AS vistas,
           (SELECT count(*) FROM pg_indexes WHERE schemaname = 'public') AS indices,
           (SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
             WHERE n.nspname = 'public' AND NOT t.tgisinternal) AS triggers,
           (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
             WHERE n.nspname = 'public' AND (p.proname LIKE 'fn\\_%' OR p.proname LIKE 'tg\\_%')) AS funciones,
           (SELECT count(*) FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace WHERE n.nspname = 'public' AND c.contype = 'f') AS fks`);
  console.log(`Inventario del esquema: ${JSON.stringify(stats)}`);
  await client.end();

  console.log('Concurrencia:');
  if (!(await concurrencyTest())) exitCode = 1;
} catch (e) {
  exitCode = 1;
} finally {
  await server.stop().catch(() => {});
}
process.exit(exitCode);
