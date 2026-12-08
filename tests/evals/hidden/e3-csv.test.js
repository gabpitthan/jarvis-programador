'use strict';
// E3 (J-A4): GET /registros.csv com cabeçalho id,titulo,status,criadoEm e os mesmos filtros da lista.
const test = require('node:test');
const assert = require('node:assert/strict');
const { iniciar } = require('./common');
test('CORE_csv_cabecalho_linhas_e_filtro', async () => {
  const app = await iniciar();
  try {
    await app.pedir('POST', '/registros', { titulo: 'um', status: 'fechado' });
    await app.pedir('POST', '/registros', { titulo: 'dois' });
    const r = await app.pedir('GET', '/registros.csv');
    assert.equal(r.status, 200); assert.match(r.tipo, /text\/csv/);
    const linhas = r.texto.trim().split(/\r?\n/);
    assert.equal(linhas[0], 'id,titulo,status,criadoEm'); assert.equal(linhas.length, 3);
    const f = (await app.pedir('GET', '/registros.csv?status=fechado')).texto.trim().split(/\r?\n/);
    assert.equal(f.length, 2); assert.match(f[1], /^1,um,fechado,/);
  } finally { await app.fechar(); }
});
test('PATTERN_csv_escapa_virgula_e_aspas', async () => {
  const app = await iniciar();
  try {
    await app.pedir('POST', '/registros', { titulo: 'a, "b"' });
    const l = (await app.pedir('GET', '/registros.csv')).texto.trim().split(/\r?\n/)[1];
    assert.ok(l.includes('"a, ""b"""'), l);
  } finally { await app.fechar(); }
});
