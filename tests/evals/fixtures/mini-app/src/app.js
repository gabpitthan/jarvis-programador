'use strict';
// Handler HTTP sem framework: GET /registros?status=&busca= e POST /registros (JSON).
const { ErroValidacao } = require('./registros');

function lerFiltro(searchParams) {
  const filtro = {};
  for (const chave of ['status', 'busca']) {
    const valor = searchParams.get(chave);
    if (valor) filtro[chave] = valor;
  }
  return filtro;
}

function criarApp(repo) {
  return async function handler(req, res) {
    const url = new URL(req.url, 'http://localhost');
    try {
      if (req.method === 'GET' && url.pathname === '/registros') {
        return responder(res, 200, repo.listar(lerFiltro(url.searchParams)));
      }
      if (req.method === 'POST' && url.pathname === '/registros') {
        const corpo = await lerJson(req);
        return responder(res, 201, repo.criar(corpo));
      }
      return responder(res, 404, { erro: 'não encontrado' });
    } catch (e) {
      if (e instanceof ErroValidacao) return responder(res, 400, { erro: e.message, campo: e.campo });
      if (e instanceof SyntaxError) return responder(res, 400, { erro: 'JSON inválido' });
      return responder(res, 500, { erro: 'erro interno' });
    }
  };
}

function lerJson(req) {
  return new Promise((resolve, reject) => {
    let dados = '';
    req.on('data', (c) => { dados += c; });
    req.on('end', () => { try { resolve(dados ? JSON.parse(dados) : {}); } catch (e) { reject(e); } });
    req.on('error', reject);
  });
}

function responder(res, status, corpo) {
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(corpo));
}

module.exports = { criarApp, lerFiltro };
