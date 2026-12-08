# Base SaaS do Jarvis

## Resultado confirmado pelo proprietário

O aluno começa com uma base funcionando e constrói o próprio produto sobre ela.
A experiência deve ser reproduzível num servidor novo, com decisões e contexto
portáteis, sem depender do histórico de conversas do SaaS Shopee.
Cobrança foi explicitamente adiada em 2026-12-08: planos controlam acesso e limites;
nenhum checkout ou evento financeiro deve ser simulado como pagamento real.

## Contrato do primeiro incremento

Template `saas`, independente do domínio Shopee/WhatsApp/Hubla, com:

- cadastro, login, logout e sessão revogável;
- conta de cliente (tenant) criada no cadastro e isolamento no backend/banco;
- painel responsivo, perfil e exemplo de cadastro de projetos por cliente;
- planos Free e Plus, limites impostos no backend e concessão administrativa
  explicitamente manual, sem representar pagamento;
- administração da plataforma separada de proprietário da conta;
- recuperação de senha por e-mail em ambiente local via Mailpit;
- instalação num diretório vazio, documentação/contexto para IA e provas com
  PostgreSQL real e navegador.

A associação inicial é uma conta cliente por usuário, como na fonte auditada.
Participação em várias organizações, equipes/convites, OAuth e cobrança são
extensões futuras; não devem ser apresentadas como funcionalidades existentes.
O template não contém dados pessoais, segredos, domínios ou migrations históricas
do projeto de referência. Componentes visuais seguem princípios extraídos do
System Design, com identidade neutra e tokens próprios.

## Stack e fronteiras

Node 22+, TypeScript, NestJS, Prisma e PostgreSQL 16 no backend; React/Vite no
frontend. A escolha reaproveita a experiência do projeto de referência sem
transportar suas integrações. Versões resolvidas devem ser fixadas no lockfile.
O servidor serve o frontend e a API na mesma origem; cookies HttpOnly de sessão,
origem validada para mutações e credenciais nunca persistidas em localStorage.
Sessões opacas aleatórias são armazenadas apenas como hash no banco.

O usuário SQL da aplicação não é superusuário, proprietário de tabelas nem
BYPASSRLS. Contexto de tenant é transacional. Autenticação e administração global
usam somente caminhos explicitamente autorizados. Ausência de contexto não
libera dados privados. Migração usa credencial separada e nunca fica na API.

## Contrato HTTP compartilhado

Prefixo `/api`; JSON; erro `{ "message": "texto seguro" }`. Não retornar stack,
senha, hash de token ou segredo. Datas ISO UTC; IDs UUID; dinheiro não participa
deste incremento. Cookies enviados com `credentials: same-origin`.

`User`: `{id,email,name,tenantId,platformAdmin}`.
`Tenant`: `{id,name,planCode,planSource,grantExpiresAt}`;
`planSource`: `FREE | MANUAL`. Expiração de concessão manual retorna ao Free.
`Plan`: `{code,name,maxProjects}`; `FREE` e `PLUS` são códigos estáveis.
`Project`: `{id,name,description,createdAt}`.
`Session`: `{user,tenant,plan}`.

| Método/caminho | Entrada/saída e permissão |
|---|---|
| `GET /health` | saúde pública sem configuração sensível |
| `POST /auth/register` | `{name,email,password,workspaceName}` → Session, 201 + cookie |
| `POST /auth/login` | `{email,password}` → Session, 200 + cookie |
| `GET /auth/me` | Session autenticada; 401 sem sessão válida |
| `POST /auth/logout` | revoga sessão + expira cookie; 204 |
| `POST /auth/forgot-password` | `{email}` → 202 sempre; e-mail com link de uso único |
| `POST /auth/reset-password` | `{token,password}` → 204; revoga sessões |
| `GET /plans` | `{plans: Plan[]}` autenticado |
| `GET /projects` | `{projects: Project[]}` do tenant autenticado |
| `POST /projects` | `{name,description}` → Project, 201; 409 se cota atingida |
| `DELETE /projects/:id` | 204 do tenant atual; 404 para alheio/inexistente |
| `GET /admin/overview` | `{tenants,users,plans}`; somente platformAdmin |
| `PATCH /admin/tenants/:id/plan` | `{planCode,expiresAt}` → Tenant; somente platformAdmin; auditoria |

Tenant e privilégios nunca são aceitos no corpo de cadastro/login/projetos.
Cadastro público jamais cria administrador. `tenants` no overview inclui
`userCount,projectCount`; `users` contém apenas campos User, nunca hashes.
Free: 3 projetos; Plus: 30 projetos. Valores são defaults configuráveis do
exemplo, não promessa comercial. Campos de texto possuem limites no servidor.
Concessão Plus exige expiração futura; Free limpa concessão. Atualização e
verificação de cota serializam por tenant para evitar ultrapassagem concorrente.

## Critérios de aceite e negativos

1. Instalação limpa: instalar, configurar segredos locais novos, migrar, subir,
   cadastrar A/B, entrar e criar projeto; reload preserva sessão e dados.
2. A não lista, exclui ou cria em nome de B, inclusive SQL direto com papel da
   aplicação; falta de contexto e reutilização do pool não vazam dados.
3. Usuário comum e dono do tenant não acessam administração. Promoção de admin
   ocorre por comando local explícito; não existe senha administrativa padrão.
4. Logout e recuperação revogam sessões; token de recuperação é expirável,
   armazenado como hash e consumido atomicamente sem invalidar por senha inválida.
5. Login/recuperação não enumeram contas. Requisições de mutação com origem
   estrangeira são recusadas; limites de tentativas protegem autenticação.
6. Limites valem sob concorrência. Concessão manual expirada perde capacidades;
   nenhuma ação representa cobrança ou pagamento confirmado.
7. Desktop/mobile: navegação, cadastro/login, dashboard, estados vazio/erro,
   planos, recuperação e administração funcionam com teclado e sem overflow.
8. Novo projeto contém bootloader, mapa, contratos e comandos reais. Outra sessão
   consegue continuar uma feature sem conhecimento do SaaS de referência.

## Pesquisa e decisões

- [OWASP — Multi-Tenant Security](https://cheatsheetseries.owasp.org/cheatsheets/Multi_Tenant_Security_Cheat_Sheet.html): contexto deriva da identidade; filtros, cache e objetos precisam de autorização por tenant.
- [PostgreSQL 16 — Row Security](https://www.postgresql.org/docs/16/ddl-rowsecurity.html): superusuário/BYPASSRLS e dono normalmente ignoram RLS; testes usam papel real restrito.
- [Claude Code — Memory](https://code.claude.com/docs/en/memory): instruções/contexto de projeto viajam no repositório, memória local não substitui contrato portátil.
- [Stripe — Entitlements](https://docs.stripe.com/billing/entitlements): capacidades e cobrança são conceitos distintos; não é seleção de provedor.

Auditoria inicial observou Jarvis `d0fc9c4` e referência SaaS `38239577`, com
checkout de deploy `456aa84d`. Não inferir versão em produção desses checkouts.
Antes deste incremento o instalador apenas instalava política/bootloaders; não
existia aplicação SaaS executável no pacote. Este documento define aceite,
não atesta implementação ou gates executados; consultar o handoff do candidato.
