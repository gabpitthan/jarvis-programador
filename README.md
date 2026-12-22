# jarvis-programador

Fonte canônica do **ENGINEERING OS / JARVIS** — a política de engenharia que governa como agentes programam em todos os projetos deste servidor.

Não é uma aplicação. É a regra geral. Um projeto de aplicação aponta para cá; ele não copia a política.

## A ideia

```
USER INTENT → AUTONOMOUS ENGINEERING → VERIFIED RESULT
```

Você descreve o resultado. O agente descobre o caminho técnico, consulta a política certa, implementa, verifica, documenta e só interrompe você quando existe decisão real de produto, risco fora do orçamento de autonomia, ou um blocker genuíno.

## Estrutura

| Caminho | Papel |
|---|---|
| `engineering-os/JARVIS_BOOT.md` | Boot sempre carregado (~12 KB): state-first, precedência de segurança, roteador |
| `engineering-os/JARVIS_CORE.md` | Núcleo normativo (~50 KB), consultado por seção |
| `engineering-os/ENGINEERING_OS_INDEX.md` | Mapa para consulta seletiva da Spec |
| `engineering-os/ENGINEERING_OS_SPEC.md` | Autoridade normativa completa (~213 KB) |
| `engineering-os/modules/` | Profundidade por concern: segurança, database, frontend, orquestração, roteamento de modelo… |
| `engineering-os/runtime/` | Protocolos e gabaritos read-only; estado vivo fica no projeto, separado por instância |
| `engineering-os/templates/` | Contratos de context capsule, checkpoint e delegação |
| `engineering-os/adapters/` | Bootloaders para Claude Code, Codex, Gemini CLI, OpenCode |
| `install.sh` | Instala o OS em um projeto (delega a `workspace/jarvis add`) |
| `workspace/jarvis` | `add`, `new` (projeto a partir de template com MANIFEST; `--profile aluno`), `up` (`--duplo`), `ls`, `profiles` |
| `profiles/aluno/` | Perfil `aluno` (curso, alunos leigos): cópia de `engineering-os/` + `modules/aluno.md`, `BOOTLOADER.md`, `GUIA_DO_ALUNO.md`; regenerado por `profiles/build-aluno.sh` |
| `tests/run.sh` | Testes do script, do gerador e da política (`tests/run.sh`) |

A camada que resolve o problema central: **a Spec nunca é carregada inteira por reflexo, e nunca é ignorada quando uma política relevante está fora do Core.** T0/T1 rodam com Core + módulos. T2+ exigem lookup dirigido na Spec e Policy Coverage preenchido antes de mudança material.

## Instalar em um projeto

```bash
./install.sh /caminho/do/projeto           # symlink — o projeto acompanha a política central
./install.sh /caminho/do/projeto --copy    # cópia congelada, para quem precisa divergir
```

Depois, uma vez por projeto:

```
Leia .engineering/jarvis/BOOTSTRAP_PROMPT.txt e instale/adapte o ENGINEERING OS
para este projeto. Faça discovery, baseline, capability detection, canonicals e
validação antes de considerar o setup pronto.
```

O bootstrap não trata o pacote como template cego: ele descobre o projeto real antes de instalar.

## Usar

```
Jarvis, adiciona exportação CSV de clientes.
```

O JARVIS escolhe sozinho entre SOLO / ASSISTED / SWARM. Você não gerencia agentes.

Guias: `engineering-os/QUICKSTART.md` (5 min) e `engineering-os/HOW_TO_USE_JARVIS.md` (completo).

## Perfil aluno e projetos de curso

Para um template usado num curso, `jarvis new <destino> --template <repo> --ref <sha> --profile aluno` gera um projeto
**autossuficiente**: política copiada para `.engineering/jarvis/` (vai para o Git do aluno), `CLAUDE.md` do aluno, `docs/progresso.md`
("Etapa 01 — não iniciada") e `docs/depois.md`, sem memória, missão, quadro nem backlog do dono, em 1 commit sem histórico.
As regras (conduzir por etapa, uma pergunta por vez com sugestão, confirmar antes de avançar, controle de escopo, fechamento de
sessão, confirmação antes de produção, SOLO com autorrevisão) vivem só em `profiles/aluno/modules/aluno.md`; o perfil `producao`
não muda. Detalhes: `workspace/README.md`. Guia para o aluno: `profiles/aluno/GUIA_DO_ALUNO.md`.

`jarvis up <projeto> --duplo` abre o tmux dividido (Opus conduz à esquerda, Sonnet executa à direita); sem a flag, uma sessão e um CLI.

## Ambiente

`engineering-os/templates/CAPABILITY_MATRIX.md` é só o gabarito. Cada CLI redescobre suas capacidades no BOOT e grava o resultado no estado da instância do projeto (`.engineering/state/instances/<id>/`); inventário de host nunca é versionado aqui.

Reavalie a matriz quando a CLI executora mudar. O OS é portátil entre agentes; as capabilities não são.

## Versão

Pacote base `engineering_os_jarvis_v9`, preservado íntegro em `engineering-os-v9-original.zip` para diff contra futuras versões upstream.
