# Evals comportamentais (N10)

Comparam o Jarvis base (`d0fc9c4`) com o candidato (`b853aba`) em execuções REAIS do Claude Code headless.

- `fixtures/mini-app/`: projeto Node 24 sem dependências (registros + filtros; bug semeado: filtro de status por substring).
- `setup.sh <base|cand> <dir>`: exporta o Jarvis do braço, gera o projeto (`jarvis new` no candidato; export manual na base) e roda `jarvis add`.
- `run-eval.sh <dir> <rótulo> <max-turns> <prompt>`: uma execução `claude -p --model sonnet` (settings de usuário e MCP desligados, `acceptEdits`, Bash restrito a npm/node/git leitura/ls).
- `grade.sh <e1|e2|e3> <dir> <rótulo>`: grader determinístico (npm test, testes ocultos em `hidden/`, diff --stat, perguntas ao usuário, teste de regressão RED→GREEN, escrita na política, estado vivo).
