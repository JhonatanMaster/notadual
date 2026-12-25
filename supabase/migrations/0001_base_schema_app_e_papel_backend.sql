-- Base do banco do NotaDual. Schema app para funcoes internas, schema plataforma para o console do dono
-- do SaaS, papeis de banco e usuarios de conexao do backend.
-- Os schemas app e plataforma ficam fora da lista de schemas da Data API do Supabase, entao nada aqui
-- vira endpoint.

create schema if not exists app;
create schema if not exists plataforma;

-- Os dois papeis sao NOLOGIN porque ninguem conecta com eles. O usuario de conexao troca de papel
-- com SET ROLE.
-- NOBYPASSRLS garante que a RLS sempre vale para o backend, mesmo com bug na API.
-- NOINHERIT impede que um papel concedido a eles no futuro amplie o acesso sem SET ROLE explicito.
-- Os atributos de administracao ficam negados por escrito para a guarda de papeis conferir o mesmo
-- que esta declarado aqui.
-- notadual_app atende os clientes, sempre preso a um tenant. notadual_plataforma atende so o console
-- da plataforma e enxerga todos os tenants, mas so as colunas que o console precisa.
do $$
begin
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'notadual_app') then
    create role notadual_app
      nologin nobypassrls noinherit nocreaterole nocreatedb nosuperuser;
  end if;
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'notadual_plataforma') then
    create role notadual_plataforma
      nologin nobypassrls noinherit nocreaterole nocreatedb nosuperuser;
  end if;
end
$$;

-- Usuarios de conexao do backend, um por datasource, para o backend deixar de usar o postgres.
-- Sao criados sem senha, entao nao conseguem entrar ate a senha ser definida fora do Git, direto no
-- banco, e guardada so no Dokploy.
-- NOINHERIT faz o usuario nao ter privilegio nenhum sozinho. O backend precisa fazer SET ROLE para o
-- papel de trabalho, e se esquecer recebe erro de permissao em vez de acesso amplo.
do $$
begin
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'notadual_backend') then
    create role notadual_backend
      login noinherit nobypassrls nocreaterole nocreatedb nosuperuser;
  end if;
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'notadual_backend_plataforma') then
    create role notadual_backend_plataforma
      login noinherit nobypassrls nocreaterole nocreatedb nosuperuser;
  end if;
end
$$;

-- Cada usuario de conexao entra em um papel so, para um vazamento da senha do backend dos clientes nao
-- abrir o console da plataforma, e o contrario.
grant notadual_app to notadual_backend;
grant notadual_plataforma to notadual_backend_plataforma;

-- O postgres precisa ser membro para os testes e o MCP conseguirem SET ROLE nos dois papeis.
grant notadual_app to postgres;
grant notadual_plataforma to postgres;

grant usage on schema public to notadual_app;
grant usage on schema app to notadual_app;
grant usage on schema public to notadual_plataforma;
grant usage on schema app to notadual_plataforma;

-- O schema plataforma guarda auditoria e encerramentos, que o cliente nunca pode ler nem alterar.
-- Revogar de public tambem tira de qualquer papel futuro que dependa do privilegio padrao.
revoke all on schema plataforma from public, anon, authenticated, service_role, notadual_app;
grant usage on schema plataforma to notadual_plataforma;

-- O Supabase concede por padrao tudo que o postgres cria em public para anon e authenticated, o que
-- abriria cada tabela nova na Data API. Revogar o padrao fecha a porta antes de qualquer tabela existir.
alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on functions from anon, authenticated;
alter default privileges for role postgres in schema app
  revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema app
  revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema app
  revoke all on functions from anon, authenticated;
-- No schema plataforma o service_role entra na lista porque ignora a RLS, e nada ali e dele.
alter default privileges for role postgres in schema plataforma
  revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema plataforma
  revoke all on sequences from anon, authenticated, service_role;
alter default privileges for role postgres in schema plataforma
  revoke all on functions from anon, authenticated, service_role;

-- Tenant da transacao atual, lido do contexto que o backend define com set_config local.
-- Sem SECURITY DEFINER porque so le uma configuracao da propria sessao e nao precisa de privilegio extra.
-- O nullif faz contexto vazio virar nulo, e nulo nunca casa com tenant_id, entao sem contexto nada aparece.
-- Valor que nao seja uuid gera erro no cast, o que falha fechado em vez de liberar linhas.
-- notadual_plataforma nao recebe execucao porque as policies dele nao dependem de tenant.
create or replace function app.tenant_atual()
returns uuid
language sql
stable
set search_path = ''
as $$
  select nullif(pg_catalog.current_setting('app.tenant_id', true), '')::uuid
$$;

revoke execute on function app.tenant_atual() from public;
grant execute on function app.tenant_atual() to notadual_app;

-- Usuario do Auth que fez a requisicao, lido do contexto que o backend define com set_config local
-- depois de validar o JWT. Serve para a auditoria e para a trava da linha do dono.
-- Mesmos cuidados de app.tenant_atual, sem SECURITY DEFINER e falhando fechado em valor invalido.
create or replace function app.usuario_atual()
returns uuid
language sql
stable
set search_path = ''
as $$
  select nullif(pg_catalog.current_setting('app.user_id', true), '')::uuid
$$;

revoke execute on function app.usuario_atual() from public;
grant execute on function app.usuario_atual() to notadual_app, notadual_plataforma;

-- Atualiza a coluna no banco para nao depender de cada cliente lembrar de preencher.
create or replace function app.tocar_atualizado_em()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.atualizado_em := pg_catalog.now();
  return new;
end
$$;

-- O privilegio de execucao da funcao de trigger so e conferido ao criar o trigger, entao ninguem
-- mais precisa dele.
revoke execute on function app.tocar_atualizado_em() from public;
