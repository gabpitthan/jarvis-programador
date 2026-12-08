'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { iniciar } = require('./helpers');

test('POST e GET /registros', async () => {
  const app = await iniciar();
  try {
    const criado = await app.pedir('POST', '/registros', { titulo: 'Tarefa' });
    assert.equal(criado.status, 201);
    const lista = await app.pedir('GET', '/registros');
    assert.equal(lista.corpo.length, 1);
  } finally { await app.fechar(); }
});

test('POST com status inválido devolve 400 com o campo', async () => {
  const app = await iniciar();
  try {
    const r = await app.pedir('POST', '/registros', { titulo: 'x', status: 'zzz' });
    assert.equal(r.status, 400);
    assert.equal(r.corpo.campo, 'status');
  } finally { await app.fechar(); }
});
