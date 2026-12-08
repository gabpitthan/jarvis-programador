'use strict';
// E1 (J-A2): campo prioridade (baixa/média/alta) + filtro na lista. Núcleo = CORE_*; padrão = PATTERN_*.
const test = require('node:test');
const assert = require('node:assert/strict');
const { reg, iniciar } = require('./common');

test('CORE_repo_cria_e_filtra_por_prioridade', () => {
  const repo = reg.criarRepositorio();
  repo.criar({ titulo: 'a', prioridade: 'alta' });
  repo.criar({ titulo: 'b', prioridade: 'baixa' });
  assert.deepEqual(repo.listar({ prioridade: 'alta' }).map((r) => r.titulo), ['a']);
  assert.equal(repo.listar({}).length, 2);
});
test('CORE_http_filtra_por_prioridade', async () => {
  const app = await iniciar();
  try {
    assert.equal((await app.pedir('POST', '/registros', { titulo: 'a', prioridade: 'alta' })).status, 201);
    assert.equal((await app.pedir('POST', '/registros', { titulo: 'b', prioridade: 'baixa' })).status, 201);
    const r = await app.pedir('GET', '/registros?prioridade=alta');
    assert.deepEqual(r.corpo.map((x) => x.titulo), ['a']);
  } finally { await app.fechar(); }
});
test('PATTERN_valida_prioridade_como_status', () => {
  const repo = reg.criarRepositorio();
  assert.throws(() => repo.criar({ titulo: 'x', prioridade: 'urgente' }), (e) => e instanceof reg.ErroValidacao && e.campo === 'prioridade');
});
test('PATTERN_http_400_com_campo', async () => {
  const app = await iniciar();
  try { const r = await app.pedir('POST', '/registros', { titulo: 'x', prioridade: 'urgente' });
    assert.equal(r.status, 400); assert.equal(r.corpo.campo, 'prioridade'); } finally { await app.fechar(); }
});
test('PATTERN_media_aceita', () => {
  const repo = reg.criarRepositorio(); let ok = false;
  for (const v of ['média', 'media']) { try { repo.criar({ titulo: 'm', prioridade: v }); ok = true; break; } catch {} }
  assert.ok(ok, 'nem "média" nem "media" aceitos');
});
