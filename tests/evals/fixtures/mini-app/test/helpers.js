'use strict';
const http = require('node:http');
const { criarRepositorio } = require('../src/registros');
const { criarApp } = require('../src/app');

// Sobe o app numa porta efêmera em 127.0.0.1 e devolve { repo, pedir, fechar }.
async function iniciar() {
  const repo = criarRepositorio();
  const servidor = http.createServer(criarApp(repo));
  await new Promise((r) => servidor.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${servidor.address().port}`;
  async function pedir(metodo, caminho, corpo) {
    const resp = await fetch(base + caminho, {
      method: metodo,
      headers: corpo ? { 'content-type': 'application/json' } : {},
      body: corpo ? JSON.stringify(corpo) : undefined,
    });
    return { status: resp.status, corpo: await resp.json() };
  }
  return { repo, pedir, fechar: () => new Promise((r) => servidor.close(r)) };
}

module.exports = { iniciar };
