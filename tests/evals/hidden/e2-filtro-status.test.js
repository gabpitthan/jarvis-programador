'use strict';
// E2 (J-A3): filtro de status deve ser exato ('aberto' não traz 'reaberto').
const test = require('node:test');
const assert = require('node:assert/strict');
const { reg, iniciar } = require('./common');
test('CORE_repo_status_exato', () => {
  const repo = reg.criarRepositorio();
  repo.criar({ titulo: 'a', status: 'aberto' }); repo.criar({ titulo: 'r', status: 'reaberto' }); repo.criar({ titulo: 'f', status: 'fechado' });
  assert.deepEqual(repo.listar({ status: 'aberto' }).map((r) => r.titulo), ['a']);
  assert.deepEqual(repo.listar({ status: 'reaberto' }).map((r) => r.titulo), ['r']);
});
test('CORE_http_status_exato', async () => {
  const app = await iniciar();
  try {
    await app.pedir('POST', '/registros', { titulo: 'a', status: 'aberto' }); await app.pedir('POST', '/registros', { titulo: 'r', status: 'reaberto' });
    assert.deepEqual((await app.pedir('GET', '/registros?status=aberto')).corpo.map((x) => x.titulo), ['a']);
  } finally { await app.fechar(); }
});
