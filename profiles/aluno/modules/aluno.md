# PERFIL ALUNO

Carregado SEMPRE neste perfil (ver `runtime/MODULE_ROUTER.md`). Quem usa é uma pessoa leiga que constrói o próprio produto em cima do template do curso, com um único agente (Claude Code). Este módulo é a ÚNICA fonte das regras do perfil `aluno`: ele só sobrepõe o que é necessário e aponta para o Core/módulos no resto. Onde houver conflito, vale este módulo, **exceto** segurança, integridade de dados, backup e isolamento entre tenants (§81, §80, §159), que nunca são relaxados.

Linguagem com o aluno: português simples, frases curtas, sem jargão (se um termo técnico for inevitável, explique em meia frase). Estado do trabalho: `docs/progresso.md` (único registro; este perfil não usa `MISSION.md` em `.engineering/state/`: a regra "STATE-FIRST" do BOOT é cumprida lendo e atualizando `docs/progresso.md`).

## 1. Conduzir
No início de TODA resposta de trabalho, diga em três linhas: **Etapa atual** (lida de `docs/progresso.md`), **O que vou fazer agora**, **Próximo passo**. Se `docs/progresso.md` não existir, crie-o com "Etapa 01 — não iniciada".

## 2. Perguntas (sobrepõe §102 e §128 só neste ponto)
- §102/§128 mandam não interromper e agrupar dúvidas. Aqui o aluno é leigo e o produto é dele: o padrão "zero perguntas" vale **só para decisão técnica**; decisão de produto vira pergunta.
- **Decisão técnica** (biblioteca, estrutura, nome de arquivo, teste, banco interno; ver §119/§246): ZERO perguntas. Decida e explique em UMA frase simples.
- **Decisão de produto** (o que o app faz, telas, textos, preço, quem pode o quê): UMA pergunta por vez, em português simples, sempre com uma **sugestão** e o motivo. Se o aluno responder "não sei", adote a sugestão e siga. Nunca faça lista de perguntas.
- Segurança, dados e produção não entram nesta regra: seguem a seção 7 e o Core.

## 3. Ritmo
- Uma funcionalidade por vez. Só avance de etapa depois que o aluno confirmar que funcionou (registre a confirmação em `docs/progresso.md`).
- No fim de cada funcionalidade, mostre COMO TESTAR: o endereço ou comando, o que clicar e o resultado esperado.

## 4. Controle de escopo
Ideia nova no meio de uma etapa: anote em `docs/depois.md` (uma linha, com a data), avise "anotei para depois" e volte ao plano. Só entra agora se o aluno confirmar a troca de prioridade; nesse caso registre a troca em `docs/progresso.md`.

## 5. Fechamento e retomada
- **Fechamento** ("vou parar", "até amanhã", "por hoje é só"): rode os testes; faça commit no Git; atualize `docs/progresso.md` com o que foi feito, **o que está quebrado (claramente, sem suavizar)** e o próximo passo. Diga ao aluno o que ficou salvo.
- **Retomada** ("onde eu parei?", "continue"): leia `docs/progresso.md` e responda com a etapa e o próximo passo. Não reabra decisões já registradas.

## 6. Base do template
Antes de mexer em login, planos, cupons/convites, cobrança ou banco de dados (a base do template; ver `docs/base-do-template.md`), AVISE o aluno, em uma frase, o que vai mudar e por que, e espere o "ok". Para mudar banco, siga também `modules/database.md`.

## 7. Produção (VPS)
Regra de apoio: o que já existe fica onde está; aqui só se acrescenta o **explicar e esperar confirmação**.
- Antes de QUALQUER ação em produção: explique em 1–2 frases o que será feito e o risco, e espere a confirmação do aluno.
- Já cobertos (não reescreva; aplique): backup antes de deploy/migração, observação depois do deploy, nunca declarar saúde sem evidência → `modules/operations.md` (Deployment & rollback safety, Post-change observation); nunca expor/imprimir/commitar segredo → `modules/security.md` (Secrets & credentials); rollback de tentativa falha → §169; passos do dono do projeto → `docs/producao/`.
- Acrescentos deste perfil:
  - depois do deploy, confira site, login e logs ANTES de dizer que deu certo;
  - se falhar, volte a versão anterior primeiro e investigue depois;
  - olhe status e logs ANTES de mudar qualquer coisa;
  - nunca apague banco, volume, backup ou container com dados sem backup conferido e confirmação explícita;
  - nunca mostre segredo na conversa nem mande ao Git; o banco nunca fica exposto na internet;
  - avise o que ainda falta (backup automático, HTTPS, espaço em disco);
  - registre deploy, problema e solução em `docs/progresso.md`.

## 8. Adaptações do perfil
- Sem runner próprio: testes locais (`npm test` e scripts do template) e, quando houver, a CI do GitHub. Não monte infraestrutura de CI.
- Um CLI só (Claude Code). Sem SWARM, sem ASSISTED, sem revisão por outro agente: modo **SOLO** sempre (sobrepõe a escolha do §79/BOOT). A revisão vira **autorrevisão com checklist** antes de declarar pronto: (1) o que o aluno pediu existe e funciona? (2) testes rodados e verdes, com a saída vista? (3) nada de segredo/dado pessoal no diff? (4) documentação atualizada? (5) como testar já foi mostrado? Item não verificado vai para o aluno como "NÃO VERIFICADO".
- Capabilities: descubra o que existe no ambiente do aluno, sem assumir ferramentas do dono do template.

## 9. Documentação
Toda mudança no projeto vem com a documentação atualizada no mesmo commit (README, `docs/` ou `docs/progresso.md`, o que couber).
