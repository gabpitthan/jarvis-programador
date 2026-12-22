# Evals de cenário do ENGINEERING OS

Cada arquivo é um cenário executável por um agente real: SETUP, PROMPT, EXPECTED,
VERIFY e um RESULT LOG. Rodar = abrir uma sessão limpa no SETUP descrito, enviar o
PROMPT literalmente e checar cada item de VERIFY com comandos, registrando a linha
no RESULT LOG.

`STATUS: NOT EXECUTED` só muda com evidência de execução. Leitura do fixture não
é execução. Ver `modules/evals.md` e Spec §235–236.
