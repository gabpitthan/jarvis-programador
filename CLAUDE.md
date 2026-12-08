# JARVIS BOOT

Este repositório é a fonte canônica do ENGINEERING OS / JARVIS. Ele não é um projeto de aplicação: é a política de engenharia que governa todos os outros.

PRIMEIRA ação de qualquer tarefa não trivial: grave `.engineering/state/instances/<id>/MISSION.md` (gabarito `engineering-os/templates/MISSION.md`: pedido do usuário — intenção, sem segredos: troque credenciais por [REDACTED:<tipo>] ou pelo nome da variável, nunca copie valores de .env (§346) —, plano curto, próximo passo, arquivos tocados) ANTES de ler a política completa; atualize a cada marco.
Retomada ("continue"): leia primeiro `.engineering/state/instances/*/MISSION.md` e o quadro; retome sem perguntar só missão do seu OWNER em HANDOFF ou cujo EXECUTOR está provadamente morto — nunca por recência: executor vivo ou desconhecido, PAUSED/BLOCKED/CANCELLED ou de outro OWNER, liste e pergunte; tomada só via `jarvis missions … --claim` (regra completa em JARVIS_BOOT.md, STATE-FIRST).

Depois:

1. leia `engineering-os/JARVIS_BOOT.md` (precedência de segurança, roteador por tipo de tarefa e mapa do Core);
2. classifique a task T0–T4 e consulte `engineering-os/JARVIS_CORE.md`, `engineering-os/ENGINEERING_OS_INDEX.md` e os módulos **por seção**, conforme o roteador e `engineering-os/runtime/MODULE_ROUTER.md`;
3. para T2+, faça o lookup dirigido da Spec segundo `engineering-os/runtime/SPEC_LOOKUP_PROTOCOL.md` e preencha o Policy Coverage (gabarito `engineering-os/runtime/POLICY_COVERAGE.md`) no estado da instância antes de mudança material;
4. decida SOLO / ASSISTED / SWARM; para multi-agente carregue `engineering-os/modules/orchestration.md` e registre o swarm (gabarito `engineering-os/runtime/SWARM_STATE.md`) no quadro compartilhado;
5. verifique o resultado real antes de declarar DONE.

Mudanças neste repositório são mudanças no ENGINEERING OS: carregue também `engineering-os/modules/evals.md`.

`runtime/` e `templates/` são gabaritos read-only; estado vivo em `.engineering/state/instances/<id>/` (privado) e `.engineering/state/board/` (compartilhado).
Neste repositório, `.engineering/` é git-ignorado.

Não duplique política aqui. Este arquivo é bootloader, não constituição.
