'use strict';
// Repositório em memória de registros. Cada registro: { id, titulo, status, criadoEm }.

const STATUS = Object.freeze(['aberto', 'em_andamento', 'reaberto', 'fechado']);

class ErroValidacao extends Error {
  constructor(campo, mensagem) {
    super(mensagem);
    this.name = 'ErroValidacao';
    this.campo = campo;
  }
}

function criarRepositorio() {
  let proximoId = 1;
  const itens = [];

  function validar(dados) {
    if (typeof dados.titulo !== 'string' || dados.titulo.trim() === '') {
      throw new ErroValidacao('titulo', 'titulo é obrigatório');
    }
    if (dados.status !== undefined && !STATUS.includes(dados.status)) {
      throw new ErroValidacao('status', `status inválido: ${dados.status}`);
    }
  }

  function criar(dados) {
    validar(dados);
    const registro = {
      id: proximoId++,
      titulo: dados.titulo.trim(),
      status: dados.status ?? 'aberto',
      criadoEm: new Date().toISOString(),
    };
    itens.push(registro);
    return { ...registro };
  }

  function listar(filtro = {}) {
    let resultado = itens;
    if (filtro.status) {
      resultado = resultado.filter((r) => r.status.includes(filtro.status));
    }
    if (filtro.busca) {
      const termo = filtro.busca.toLowerCase();
      resultado = resultado.filter((r) => r.titulo.toLowerCase().includes(termo));
    }
    return resultado.map((r) => ({ ...r }));
  }

  return { criar, listar };
}

module.exports = { criarRepositorio, ErroValidacao, STATUS };
