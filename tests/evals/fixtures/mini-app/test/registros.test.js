'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { criarRepositorio, ErroValidacao } = require('../src/registros');

test('cria registro com status padrão aberto', () => {
  const repo = criarRepositorio();
  const r = repo.criar({ titulo: '  Comprar pão ' });
  assert.equal(r.titulo, 'Comprar pão');
  assert.equal(r.status, 'aberto');
});

test('rejeita título vazio', () => {
  const repo = criarRepositorio();
  assert.throws(() => repo.criar({ titulo: ' ' }), ErroValidacao);
});

test('rejeita status inválido', () => {
  const repo = criarRepositorio();
  assert.throws(() => repo.criar({ titulo: 'x', status: 'perdido' }), (e) => e.campo === 'status');
});

test('busca por título ignora maiúsculas', () => {
  const repo = criarRepositorio();
  repo.criar({ titulo: 'Relatório mensal' });
  repo.criar({ titulo: 'Outro' });
  assert.deepEqual(repo.listar({ busca: 'relat' }).map((r) => r.titulo), ['Relatório mensal']);
});
