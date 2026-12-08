'use strict';
const http = require('node:http');
const { criarRepositorio } = require('./registros');
const { criarApp } = require('./app');

const porta = Number(process.env.PORT || 3000);
http.createServer(criarApp(criarRepositorio())).listen(porta, '127.0.0.1', () => {
  console.log(`ouvindo em http://127.0.0.1:${porta}`);
});
