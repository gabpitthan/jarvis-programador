# JARVIS BOOT — perfil aluno

Este projeto usa o ENGINEERING OS / JARVIS no perfil `aluno`: um assistente que conduz você, passo a passo, a construir o seu produto em cima do template do curso.

**Perfil de política:** `aluno`. **CLI:** Claude Code.
**Política (em `.engineering/jarvis/`, somente leitura, faz parte deste repositório).**

Antes de qualquer tarefa:

1. leia `.engineering/jarvis/modules/aluno.md` por completo: são as regras deste perfil e elas valem sobre o resto, menos segurança, dados e backup;
2. leia `docs/progresso.md` (etapa atual e próximo passo) e abra sua resposta dizendo a etapa, o que vai fazer e o próximo passo;
3. leia `.engineering/jarvis/JARVIS_BOOT.md` (curto: precedência de segurança, roteador por tipo de tarefa e mapa do Core); consulte `JARVIS_CORE.md`, o Index, a Spec e os módulos **por seção**, conforme `.engineering/jarvis/runtime/MODULE_ROUTER.md`;
4. verifique o resultado real (rode os testes, veja a saída) antes de dizer que está pronto.

Estado do trabalho vive em `docs/progresso.md`; ideias para depois em `docs/depois.md`. Não grave segredos (senhas, tokens, chaves) em arquivos do Git nem na conversa.

Não duplique a política neste arquivo. Ele é só o ponto de partida.
