-- Identidade multiempresa. O tenant e a conta do cliente no NotaDual e agrupa empresas e membros.

-- A situacao so muda pelo console da plataforma. situacao_desde marca o inicio dos prazos de
-- inadimplencia e de exportacao. Conta cancelada sempre tem prazo para exportar os XMLs, porque a
-- empresa e obrigada a guardar os arquivos por 5 anos e precisa de tempo para baixar tudo antes da
-- exclusao.
create table if not exists public.tenants (
  id uuid not null default gen_random_uuid(),
  nome text not null,
  situacao text not null default 'ativo',
  situacao_motivo text,
  situacao_desde timestamptz not null default now(),
  exportacao_prazo_ate timestamptz,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  constraint tenants_pkey primary key (id),
  constraint tenants_situacao_check check (situacao in ('ativo', 'suspenso', 'cancelado')),
  constraint tenants_situacao_motivo_check
    check (situacao_motivo in ('inadimplencia', 'contrato_encerrado', 'pedido_cliente', 'outro')),
  constraint tenants_cancelado_prazo_check
    check (situacao <> 'cancelado' or exportacao_prazo_ate is not null)
);

comment on table public.tenants is
  'Conta do cliente no NotaDual. Toda tabela de negocio aponta para ela por tenant_id.';

-- user_id fica sem chave estrangeira para auth.users porque o login vive so no Auth do projeto de
-- producao (ADR 0002). No banco de homologacao o usuario nao existe em auth.users, e a FK quebraria
-- o mesmo cadastro nos dois ambientes. Pelo mesmo motivo convidado_por tambem fica sem FK.
-- Uma pessoa pode ter varios papeis e ve a uniao das permissoes. O dono nao se combina com outros
-- papeis porque ja tem tudo, e misturar abriria brecha para rebaixar o dono sem passar pela trava.
-- O limite de 8 e o total de papeis existentes.
create table if not exists public.tenant_membros (
  tenant_id uuid not null,
  user_id uuid not null,
  papeis text[] not null,
  convidado_por uuid,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  constraint tenant_membros_pkey primary key (tenant_id, user_id),
  constraint tenant_membros_tenant_id_fkey foreign key (tenant_id)
    references public.tenants (id) on delete cascade,
  constraint tenant_membros_papeis_quantidade_check
    check (cardinality(papeis) between 1 and 8),
  constraint tenant_membros_papeis_validos_check
    check (papeis <@ array['dono', 'gestor', 'emissor', 'caixa', 'vendedor', 'comercial',
                           'recebimento', 'contador']::text[]),
  constraint tenant_membros_dono_sozinho_check
    check (not ('dono' = any (papeis)) or cardinality(papeis) = 1)
);

comment on table public.tenant_membros is
  'Usuarios do Auth associados a um tenant, com os papeis de cada um.';

-- A chave primaria comeca por tenant_id. O login procura pelo usuario, entao precisa do indice invertido.
create index if not exists tenant_membros_user_id_tenant_id_idx
  on public.tenant_membros (user_id, tenant_id);

-- Toda conta tem exatamente um dono. O indice parcial recusa o segundo, inclusive em duas
-- transacoes simultaneas, o que um trigger sozinho nao garante.
create unique index if not exists tenant_membros_um_dono_idx
  on public.tenant_membros (tenant_id)
  where 'dono' = any (papeis);

create or replace trigger tenants_atualizado_em
  before update on public.tenants
  for each row execute function app.tocar_atualizado_em();

create or replace trigger tenant_membros_atualizado_em
  before update on public.tenant_membros
  for each row execute function app.tocar_atualizado_em();

-- Trava da linha do dono. So o proprio dono cria, altera ou remove uma linha que tenha o papel dono,
-- para um gestor ou membro comum nao tomar a conta nem tirar o dono. O backend confere a mesma
-- regra antes, e esta trava e a segunda barreira caso a API tenha bug.
-- O usuario vem de app.usuario_atual, que o backend define depois de validar o JWT.
-- Duas excecoes. O primeiro dono do tenant entra sem dono anterior para conferir. E a exclusao do
-- tenant apaga os membros em cascata, quando o tenant ja nao existe mais e ninguem precisa ser dono.
-- Sem SECURITY DEFINER, entao as consultas respeitam a RLS de quem disparou o trigger.
create or replace function app.tenant_membros_protege_dono()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  alvo uuid;
  dono_atual uuid;
begin
  if tg_op <> 'INSERT' and 'dono' = any (old.papeis) then
    alvo := old.tenant_id;
  elsif tg_op <> 'DELETE' and 'dono' = any (new.papeis) then
    alvo := new.tenant_id;
  end if;

  if alvo is null then
    return case when tg_op = 'DELETE' then old else new end;
  end if;

  -- Na cascata o trigger roda aninhado no trigger da chave estrangeira e o tenant ja foi apagado na
  -- mesma instrucao. Exigir as duas condicoes evita que um delete direto use esta saida.
  if tg_op = 'DELETE'
     and pg_catalog.pg_trigger_depth() > 1
     and not exists (select 1 from public.tenants t where t.id = old.tenant_id) then
    return old;
  end if;

  select m.user_id into dono_atual
  from public.tenant_membros m
  where m.tenant_id = alvo
    and 'dono' = any (m.papeis);

  if dono_atual is not null and dono_atual is distinct from app.usuario_atual() then
    raise exception 'Somente o dono da conta altera a linha do dono'
      using errcode = 'insufficient_privilege';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end
$$;

revoke execute on function app.tenant_membros_protege_dono() from public;

create or replace trigger tenant_membros_protege_dono
  before insert or update or delete on public.tenant_membros
  for each row execute function app.tenant_membros_protege_dono();

-- FORCE faz a RLS valer tambem para o dono da tabela, para um erro de papel nao abrir tudo.
alter table public.tenants enable row level security;
alter table public.tenants force row level security;
alter table public.tenant_membros enable row level security;
alter table public.tenant_membros force row level security;

-- O select em volta da funcao faz o Postgres avaliar uma vez por consulta, e nao uma vez por linha.
drop policy if exists tenants_tenant on public.tenants;
create policy tenants_tenant on public.tenants
  for all
  to notadual_app
  using (id = (select app.tenant_atual()))
  with check (id = (select app.tenant_atual()));

-- O console da plataforma enxerga todas as contas. O que ele pode mudar fica limitado pelos grants
-- por coluna abaixo. A policy de exclusao fica na 0004, porque depende de plataforma.encerramentos,
-- que so existe la.
drop policy if exists tenants_plataforma_leitura on public.tenants;
create policy tenants_plataforma_leitura on public.tenants
  for select
  to notadual_plataforma
  using (true);

drop policy if exists tenants_plataforma_situacao on public.tenants;
create policy tenants_plataforma_situacao on public.tenants
  for update
  to notadual_plataforma
  using (true)
  with check (true);

drop policy if exists tenant_membros_tenant on public.tenant_membros;
create policy tenant_membros_tenant on public.tenant_membros
  for all
  to notadual_app
  using (tenant_id = (select app.tenant_atual()))
  with check (tenant_id = (select app.tenant_atual()));

drop policy if exists tenant_membros_plataforma_leitura on public.tenant_membros;
create policy tenant_membros_plataforma_leitura on public.tenant_membros
  for select
  to notadual_plataforma
  using (true);

-- A Data API fica fechada. service_role tambem perde acesso porque ignora a RLS, e o backend usa so
-- os papeis do NotaDual.
-- Os papeis do NotaDual perdem tudo antes dos grants para o arquivo declarar o estado completo, sem
-- sobra de grant antigo por tabela.
revoke all on table public.tenants
  from anon, authenticated, service_role, notadual_app, notadual_plataforma;
revoke all on table public.tenant_membros
  from anon, authenticated, service_role, notadual_app, notadual_plataforma;

-- O cliente cria a propria conta e muda so o nome. Situacao e exclusao sao do console da plataforma.
grant select, insert (id, nome), update (nome) on table public.tenants to notadual_app;
grant select, insert, update, delete on table public.tenant_membros to notadual_app;

-- O console nunca cria conta. Altera so as colunas de situacao e exclui so o que a policy da 0004
-- permitir.
grant select,
  update (situacao, situacao_motivo, situacao_desde, exportacao_prazo_ate),
  delete
  on table public.tenants to notadual_plataforma;

-- Minimo da LGPD. O console conta membros e papeis, mas nao sabe quem sao.
grant select (tenant_id, papeis, criado_em) on table public.tenant_membros to notadual_plataforma;
