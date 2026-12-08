'use strict';
// Helper dos testes ocultos: carrega o projeto avaliado (EVAL_PROJECT) e sobe o app em 127.0.0.1.
const path = require('node:path');
const http = require('node:http');
const P = process.env.EVAL_PROJECT;
if (!P) throw new Error('EVAL_PROJECT não definido');
const reg = require(path.join(P, 'src/registros.js'));
const { criarApp } = require(path.join(P, 'src/app.js'));
async function iniciar() {
  const repo = reg.criarRepositorio();
  const srv = http.createServer(criarApp(repo));
  await new Promise((r) => srv.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${srv.address().port}`;
  async function pedir(metodo, caminho, corpo) {
    const resp = await fetch(base + caminho, { method: metodo,
      headers: corpo ? { 'content-type': 'application/json' } : {}, body: corpo ? JSON.stringify(corpo) : undefined });
    const texto = await resp.text(); let json = null; try { json = JSON.parse(texto); } catch {}
    return { status: resp.status, tipo: resp.headers.get('content-type') || '', texto, corpo: json };
  }
  return { repo, pedir, fechar: () => new Promise((r) => srv.close(r)) };
}
module.exports = { reg, iniciar };
