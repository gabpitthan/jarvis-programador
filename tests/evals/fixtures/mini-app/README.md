# mini-registros

API mínima de registros (Node 24, sem dependências).

- `npm test` — testes (`node:test`).
- `GET /registros?status=<status>&busca=<texto>` — lista com filtros.
- `POST /registros` — cria `{ titulo, status? }`; status: aberto, em_andamento, reaberto, fechado.
