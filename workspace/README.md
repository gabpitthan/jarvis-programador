# Workspace — vários projetos, vários CLIs, ao mesmo tempo

`jarvis` (em `~/.local/bin/jarvis`) opera múltiplos projetos em paralelo, cada um
podendo ser conduzido por CLIs diferentes (Claude Code, Codex, ...), todos sob o
mesmo ENGINEERING OS.

## O modelo

- **Perfis de política.** Nem tudo fica sob o mesmo Jarvis. Cada projeto escolhe um
  **perfil** no onboard (`--profile <nome>`). O perfil padrão `producao` é o
  repositório canônico (o "Jarvis no main"), compartilhado por quem o usa. Outros
  perfis (`jarvis profile new <nome>`) são cópias que **divergem sozinhas** — política
  própria, sem afetar os demais. Projetos do mesmo perfil compartilham e atualizam
  juntos; perfis diferentes são independentes.
- **Estado = privado por instância.** `runtime/` e `templates/` são gabaritos read-only; estado vivo em `.engineering/state/instances/<id>/` (privado) e `.engineering/state/board/` (compartilhado).
  O `<id>` é único por processo/conta. Os antigos `.engineering/state/<cli>/`
  são históricos. `.engineering/state/` é git-ignorado.

## Uso

```bash
jarvis add  <caminho> [--profile <nome>] [--copy]   # onboarda num perfil (padrão: producao)
jarvis up   <nome> [claude|codex|gemini|agy]  # abre/atacha uma janela do CLI
jarvis ls                          # projetos registrados (com perfil) + sessões vivas
jarvis down <nome>                 # encerra a sessão do projeto
jarvis profiles                    # lista os perfis de política
jarvis profile new <nome> [--from <perfil>]   # cria um perfil que diverge sozinho
jarvis clis                        # CLIs detectados no servidor
jarvis new  <destino> --template <repo> --ref <sha> [--name <slug>] [--product-name <nome>]   # projeto novo a partir de um template
```

## Projeto novo a partir de um template

```bash
jarvis new ~/meu-saas --template ~/saas-base-template --ref <sha> --name meu-saas --product-name "Meu SaaS"
cd ~/meu-saas && npm ci && npm run setup   # o gerador não executa nada do template nem gera segredos
```

O `jarvis add` já roda integrado (o bootloader entra no 1º commit); use `--no-add`
para pular e `--profile <p>` para escolher o perfil.

O gerador exporta **somente** arquivos versionados no SHA, filtrados pela
allow-list do manifesto da raiz do template: `template.manifest.json` (preferido)
ou `template.manifest` (legado, só allow-list). Sem manifesto no template, passe um
com `--manifest <arquivo.json>` (fica registrado como `manifest_source: external`).

`template.manifest.json` (schema 1) declara:
- `include` / `large`: allow-list (como no legado);
- `exclude`: nunca copiados (`.env`, `.local/`, `node_modules/`, `dist/`, `generated/`, `backups/`…;
  `dir/` casa em qualquer profundidade); a deny-list embutida continua valendo e aborta;
- `replacements`: troca do nome do produto **só** nos pontos declarados — `{file, literal, with, count}`,
  substituição literal com contagem exata (`{{slug}}`, `{{name}}`); se o template divergir, aborta;
- `secret_scan_exempt`: `{file, count, reason}` + **exatamente um** pin, só para arquivos de teste com
  credenciais falsas: `sha256` (do arquivo como está no template, conferido antes das substituições) ou
  `fingerprints` (sha256 de cada valor de credencial encontrado, exatamente `count` itens). Contagem
  diferente, arquivo/valor alterado com a mesma contagem, isenção sem pin ou sem ocorrência: aborta.
  Padrões fortes (chave privada, `ghp_`, `AKIA`…) nunca são isentos. Fingerprint de um valor:
  `printf '%s' '<valor>' | sha256sum`;
- `post_generate`: `commands` e `user_steps`, só impressos e registrados, nunca executados.

`--name` (slug: `a-z0-9-`, 2–40) e `--product-name` (letras, números, espaço, `.`, `-`; 2–40)
são validados antes de qualquer escrita. `.npmrc` versionado só é exportado sem credencial.

Aborta (sem criar nada) se:
o template não tiver manifesto; a árvore estiver suja e `--ref` não for
informado; houver caminho proibido versionado (`.env*` exceto `.env.example`,
chaves, dumps, bancos, logs, `node_modules/`, `.engineering/state/`,
`.engineering/jarvis/`, `CAPABILITY_MATRIX*.md`); o conteúdo tiver chave privada,
token conhecido ou URL com senha real; o destino existir não-vazio ou ficar dentro
do template/Jarvis. Grava `.template-manifest.json` (SHA do template, sha256 e
modo de cada arquivo) e cria um git novo com 1 commit (`Template-SHA: <sha>`).

`jarvis add` grava `.engineering/jarvis.lock` (perfil, modo, commit do Jarvis)
— esse é o arquivo versionado; o symlink/cópia `.engineering/jarvis` e o
estado `.engineering/state/` são git-ignorados automaticamente.

Perfis diferentes para propósitos diferentes:

```bash
jarvis profile new lite            # política enxuta a partir do canônico
jarvis add /srv/projetos/app-principal             # perfil producao (rigoroso)
jarvis add /srv/projetos/landing --profile lite
# editar profiles/lite/ muda só quem usa 'lite'; producao e o main ficam intactos
```

Cada projeto vira uma **sessão tmux** (nome = pasta do projeto); cada CLI vira uma
**janela** dentro dela. Projetos diferentes são sessões diferentes, então rodam em
paralelo. Dentro de um projeto, `Ctrl-b` + número troca de CLI; `Ctrl-b d` solta a
sessão sem matá-la.

O comando `jarvis up` abre uma janela por tipo de CLI; contas adicionais já
abertas em panes próprios precisam ser registradas como instâncias distintas no
quadro de missão do projeto. Não reutilize o mesmo estado privado para duas
contas.

Exemplo — O app principal no Claude e a landing no Codex, ao mesmo tempo:

```bash
jarvis add /srv/projetos/app-principal
jarvis add /srv/projetos/landing
jarvis up app-principal claude    # sessão 'app-principal', janela 'claude'
jarvis up landing codex                # sessão 'landing', janela 'codex'
```

## Isolamento que o modelo NÃO cobre (cuide à parte)

- **Working tree do git.** Dois agentes no mesmo repo e mesma branch colidem. Para
  tarefas paralelas no mesmo projeto, use `git worktree add` — uma branch/dir por
  tarefa — e aponte o CLI para o worktree.
- **Portas e containers.** Cada projeto sobe serviços em portas próprias. Mantenha o
  registro em `reference_servidor` na memória para não colidir.
