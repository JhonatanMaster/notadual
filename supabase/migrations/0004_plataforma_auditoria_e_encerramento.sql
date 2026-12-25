-- Auditoria e encerramento de contas do console da plataforma.
-- As tabelas ficam no schema plataforma, fora da Data API e sem acesso de notadual_app, e nao tem
-- chave estrangeira para public.tenants. Elas precisam sobreviver a exclusao da conta, porque sao a
-- prova de que o cliente foi avisado e teve prazo para exportar os XMLs antes de tudo ser apagado.

-- So insercao, com hash encadeado. Cada linha guarda o hash da anterior, entao alterar ou apagar uma
-- linha no meio quebra a corrente e aparece na conferencia.
-- tenant_id sem FK de proposito, para a linha continuar valendo depois da exclusao do tenant.
-- reter_ate tem no minimo 5 anos, prazo do CDC para a acao de reparacao. Depois disso a rotina de
-- purga pode apagar a linha, deixando registrada a propria purga.
create table if not exists plataforma.auditoria (
  id bigint generated always as identity,
  ocorrido_em timestamptz not null default now(),
  ator_user_id uuid,
  ator_tipo text not null,
  acao text not null,
  tenant_id uuid,
  alvo jsonb,
  motivo text,
  ip inet,
  hash_anterior text,
  hash text not null,
  reter_ate timestamptz not null,
  constraint auditoria_pkey primary key (id),
  constraint auditoria_ator_tipo_check check (ator_tipo in ('admin', 'sistema', 'dono')),
  constraint auditoria_acao_check check (acao in (
    'conta_suspensa', 'conta_reativada', 'conta_cancelada', 'dossie_gerado', 'conta_excluida',
    'purga_executada', 'aviso_enviado')),
  constraint auditoria_hash_check check (hash ~ '^[0-9a-f]{64}$'),
  constraint auditoria_hash_anterior_check check (hash_anterior ~ '^[0-9a-f]{64}$'),
  constraint auditoria_reter_ate_check check (reter_ate >= ocorrido_em + interval '5 years'),
  -- Duas linhas apontando para o mesmo hash anterior seriam uma corrente bifurcada. O unique recusa
  -- em vez de deixar passar calado.
  constraint auditoria_hash_anterior_key unique (hash_anterior)
);

comment on table plataforma.auditoria is
  'Acoes do console da plataforma e das rotinas de encerramento. So insercao, com hash encadeado.';

-- Ordem da corrente. Tambem serve para a linha do tempo do console.
create index if not exists auditoria_ocorrido_em_id_idx
  on plataforma.auditoria (ocorrido_em desc, id desc);

-- Hash de uma linha, usado pelo trigger e pela conferencia da corrente.
-- O texto vem de um array jsonb, que tem saida canonica e separa os campos sem ambiguidade. As datas
-- entram como epoch para o resultado nao depender do fuso nem do formato de data da sessao.
create or replace function plataforma.auditoria_calcular_hash(a plataforma.auditoria)
returns text
language sql
stable
set search_path = ''
as $$
  select pg_catalog.encode(
    pg_catalog.sha256(pg_catalog.convert_to(
      pg_catalog.jsonb_build_array(
        a.hash_anterior,
        a.id,
        extract(epoch from a.ocorrido_em),
        a.ator_user_id,
        a.ator_tipo,
        a.acao,
        a.tenant_id,
        a.alvo,
        a.motivo,
        a.ip::text,
        extract(epoch from a.reter_ate)
      )::text,
      'UTF8')),
    'hex')
$$;

revoke execute on function plataforma.auditoria_calcular_hash(plataforma.auditoria) from public;
grant execute on function plataforma.auditoria_calcular_hash(plataforma.auditoria)
  to notadual_plataforma;

-- Preenche data, prazo e hashes no banco, para quem insere nao conseguir escolher nenhum deles.
-- A trava de sessao serializa as insercoes ate o commit. Sem ela duas transacoes leriam a mesma
-- ultima linha e a corrente bifurcaria. A chave 7271001 e arbitraria e reservada para esta corrente.
-- ocorrido_em usa clock_timestamp depois da trava, e nao now, porque now e o inicio da transacao. Uma
-- transacao que esperou a trava teria data anterior a da linha que ela encadeia.
-- So read committed enxerga a linha que a transacao anterior acabou de gravar. Em repeatable read a
-- ultima linha lida seria velha e a corrente bifurcaria, por isso o trigger recusa.
-- Quem insere pode deixar reter_ate nulo para ficar com o minimo de 5 anos.
create or replace function plataforma.auditoria_encadear()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  ultimo text;
begin
  if pg_catalog.current_setting('transaction_isolation') <> 'read committed' then
    raise exception 'A auditoria da plataforma so aceita insercao em read committed'
      using errcode = 'object_not_in_prerequisite_state';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(7271001);

  new.ocorrido_em := pg_catalog.clock_timestamp();
  if new.reter_ate is null then
    new.reter_ate := new.ocorrido_em + interval '5 years';
  end if;

  select a.hash into ultimo
  from plataforma.auditoria a
  order by a.ocorrido_em desc, a.id desc
  limit 1;

  new.hash_anterior := ultimo;
  new.hash := plataforma.auditoria_calcular_hash(new);
  return new;
end
$$;

revoke execute on function plataforma.auditoria_encadear() from public;

-- Nada altera a auditoria, nem o dono da tabela. Apagar so depois do prazo de retencao, pela purga.
-- O truncate tambem e barrado porque passaria por cima dos triggers de linha.
create or replace function plataforma.auditoria_protege()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.reter_ate <= pg_catalog.now() then
      return old;
    end if;
    raise exception 'Linha da auditoria da plataforma ainda dentro do prazo de retencao'
      using errcode = 'restrict_violation';
  end if;

  raise exception 'A auditoria da plataforma nao aceita %', tg_op
    using errcode = 'restrict_violation';
end
$$;

revoke execute on function plataforma.auditoria_protege() from public;

create or replace trigger auditoria_encadear
  before insert on plataforma.auditoria
  for each row execute function plataforma.auditoria_encadear();

create or replace trigger auditoria_protege
  before update or delete on plataforma.auditoria
  for each row execute function plataforma.auditoria_protege();

create or replace trigger auditoria_protege_truncate
  before truncate on plataforma.auditoria
  for each statement execute function plataforma.auditoria_protege();

-- Um encerramento por conta, com o que o dossie em PDF precisa provar. Os dados de identificacao sao
-- copiados para ca porque o tenant, os membros e as empresas deixam de existir na exclusao.
-- Depois do dossie a linha congela, porque o sha256 gravado precisa continuar batendo com o PDF.
create table if not exists plataforma.encerramentos (
  id uuid not null default gen_random_uuid(),
  tenant_id uuid not null,
  tenant_nome text,
  cnpjs text[],
  dono_user_id uuid,
  dono_email text,
  contrato_ref text,
  motivo text,
  solicitado_por uuid,
  solicitado_em timestamptz,
  cancelado_em timestamptz,
  excluido_em timestamptz,
  avisos jsonb,
  exportacao_resumo jsonb,
  contagens jsonb,
  dossie_path text,
  dossie_sha256 text,
  dossie_gerado_em timestamptz,
  reter_ate timestamptz,
  criado_em timestamptz not null default now(),
  constraint encerramentos_pkey primary key (id),
  constraint encerramentos_tenant_id_key unique (tenant_id),
  constraint encerramentos_dossie_sha256_check check (dossie_sha256 ~ '^[0-9a-f]{64}$')
);

comment on table plataforma.encerramentos is
  'Encerramento de cada conta, com dossie e prazo de retencao. Sobrevive a exclusao do tenant.';

-- Depois do dossie, a unica mudanca aceita e registrar a exclusao uma vez. A comparacao por jsonb
-- confere todas as colunas, inclusive as que forem criadas no futuro.
-- Apagar so depois do prazo de retencao. Sem prazo definido a linha nao sai, para um encerramento
-- incompleto nao sumir antes do dossie.
create or replace function plataforma.encerramentos_protege()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if old.dossie_sha256 is null then
      return new;
    end if;
    if old.excluido_em is null
       and new.excluido_em is not null
       and (pg_catalog.to_jsonb(new) - 'excluido_em') = (pg_catalog.to_jsonb(old) - 'excluido_em') then
      return new;
    end if;
    raise exception 'Encerramento com dossie gerado so aceita registrar a exclusao uma vez'
      using errcode = 'restrict_violation';
  end if;

  if tg_op = 'DELETE' then
    if old.reter_ate is not null and old.reter_ate <= pg_catalog.now() then
      return old;
    end if;
    raise exception 'Encerramento ainda dentro do prazo de retencao'
      using errcode = 'restrict_violation';
  end if;

  raise exception 'Encerramentos nao aceitam %', tg_op
    using errcode = 'restrict_violation';
end
$$;

revoke execute on function plataforma.encerramentos_protege() from public;

create or replace trigger encerramentos_protege
  before update or delete on plataforma.encerramentos
  for each row execute function plataforma.encerramentos_protege();

create or replace trigger encerramentos_protege_truncate
  before truncate on plataforma.encerramentos
  for each statement execute function plataforma.encerramentos_protege();

alter table plataforma.auditoria enable row level security;
alter table plataforma.auditoria force row level security;
alter table plataforma.encerramentos enable row level security;
alter table plataforma.encerramentos force row level security;

-- Sem policy de update na auditoria, como segunda barreira alem do trigger.
drop policy if exists auditoria_plataforma_leitura on plataforma.auditoria;
create policy auditoria_plataforma_leitura on plataforma.auditoria
  for select
  to notadual_plataforma
  using (true);

drop policy if exists auditoria_plataforma_registro on plataforma.auditoria;
create policy auditoria_plataforma_registro on plataforma.auditoria
  for insert
  to notadual_plataforma
  with check (true);

drop policy if exists auditoria_plataforma_purga on plataforma.auditoria;
create policy auditoria_plataforma_purga on plataforma.auditoria
  for delete
  to notadual_plataforma
  using (true);

drop policy if exists encerramentos_plataforma on plataforma.encerramentos;
create policy encerramentos_plataforma on plataforma.encerramentos
  for all
  to notadual_plataforma
  using (true)
  with check (true);

revoke all on table plataforma.auditoria
  from public, anon, authenticated, service_role, notadual_app, notadual_plataforma;
revoke all on table plataforma.encerramentos
  from public, anon, authenticated, service_role, notadual_app, notadual_plataforma;
revoke all on sequence plataforma.auditoria_id_seq
  from public, anon, authenticated, service_role, notadual_app, notadual_plataforma;

-- id, ocorrido_em e os hashes ficam de fora porque o banco preenche.
grant select,
  insert (ator_user_id, ator_tipo, acao, tenant_id, alvo, motivo, ip, reter_ate),
  delete
  on table plataforma.auditoria to notadual_plataforma;

grant select, insert, update, delete on table plataforma.encerramentos to notadual_plataforma;

-- Policy de exclusao de tenant do console, criada aqui porque depende de plataforma.encerramentos.
-- O console so apaga conta cancelada que ja tenha dossie com sha256. Conta ativa, suspensa ou sem
-- dossie fica de fora e o delete afeta zero linhas. A cascata leva membros e empresas, e auditoria e
-- encerramento ficam porque nao tem FK para o tenant.
drop policy if exists tenants_plataforma_exclusao on public.tenants;
create policy tenants_plataforma_exclusao on public.tenants
  for delete
  to notadual_plataforma
  using (
    situacao = 'cancelado'
    and exists (
      select 1
      from plataforma.encerramentos e
      where e.tenant_id = tenants.id
        and e.dossie_sha256 is not null
    )
  );
