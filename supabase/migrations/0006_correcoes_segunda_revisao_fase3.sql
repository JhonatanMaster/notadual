-- Correcoes da segunda revisao da fase 3. As migrations 0001 a 0005 ja estao aplicadas na homologacao e
-- nao se editam, entao tudo que muda nelas vem para ca.
-- NOTE: migrations e testes tem numeracao propria. Esta migration 0006 nao tem relacao com o teste
-- supabase/tests/0006_auditoria_repeatable_read.sql.

-- ========== Dono obrigatorio

-- Mesma regra da 0005, agora falhando fechado. A funcao e SECURITY DEFINER para enxergar a conta inteira
-- no commit, mesmo que app.tenant_id tenha mudado no meio da transacao, e isso so funciona se o dono da
-- funcao ignorar a RLS. Com um dono que respeita a RLS a consulta poderia nao achar a conta e a checagem
-- passaria calada, deixando a conta sem dono. Dentro do SECURITY DEFINER o current_user e o dono da
-- funcao, entao a conferencia olha os atributos dele e recusa a mudanca em vez de deixar passar.
-- O create or replace mantem o dono atual da funcao, que e o postgres.
create or replace function app.conta_exige_dono()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  alvos uuid[] := '{}';
  alvo uuid;
  donos bigint;
begin
  if not exists (
      select 1
      from pg_catalog.pg_roles r
      where r.rolname = current_user
        and (r.rolsuper or r.rolbypassrls)) then
    raise exception 'app.conta_exige_dono precisa de um dono que ignore a RLS, e o papel % nao ignora',
      current_user
      using errcode = 'object_not_in_prerequisite_state';
  end if;

  if tg_table_name = 'tenants' then
    alvos := alvos || new.id;
  else
    if tg_op <> 'INSERT' then
      alvos := alvos || old.tenant_id;
    end if;
    if tg_op <> 'DELETE' then
      alvos := alvos || new.tenant_id;
    end if;
  end if;

  foreach alvo in array alvos loop
    if exists (select 1 from public.tenants t where t.id = alvo) then
      select count(*) into donos
      from public.tenant_membros m
      where m.tenant_id = alvo
        and 'dono' = any (m.papeis);

      if donos <> 1 then
        raise exception 'A conta % ficaria sem dono', alvo
          using errcode = 'integrity_constraint_violation';
      end if;
    end if;
  end loop;

  return null;
end
$$;

revoke execute on function app.conta_exige_dono()
  from public, anon, authenticated, service_role;

-- ========== Situacao da conta

-- situacao_desde e do banco. O trigger tenants_situacao_desde da 0005 grava a data quando a situacao
-- muda e ignora o valor enviado pelo console. Tirar o update da coluna deixa a regra explicita e faz a
-- tentativa falhar com erro de permissao, em vez de ser ignorada em silencio.
revoke update (situacao_desde) on table public.tenants from notadual_plataforma;

-- A conta so sai depois de vencido o prazo de exportacao, para o cliente nao perder os XMLs antes da
-- data prometida no aviso. Se o cliente pedir a exclusao antes, o console antecipa o prazo e registra
-- a antecipacao na auditoria.
-- O dossie continua precisando ser do cancelamento atual, como na 0005.
drop policy if exists tenants_plataforma_exclusao on public.tenants;
create policy tenants_plataforma_exclusao on public.tenants
  for delete
  to notadual_plataforma
  using (
    situacao = 'cancelado'
    and exportacao_prazo_ate <= now()
    and exists (
      select 1
      from plataforma.encerramentos e
      where e.tenant_id = tenants.id
        and e.dossie_sha256 is not null
        and e.dossie_gerado_em >= tenants.situacao_desde
    )
  );

-- ========== Encerramentos

-- Encerramento abandonado e o que ficou sem dossie porque a conta voltou a ativa ou suspensa antes dele.
-- Aberto ele bloquearia o encerramento do proximo cancelamento e guardaria dado pessoal sem prazo.
alter table plataforma.encerramentos add column if not exists abandonado_em timestamptz;

comment on column plataforma.encerramentos.abandonado_em is
  'Quando o encerramento sem dossie foi abandonado, pela reativacao da conta ou pelo console. Preenchida pelo banco.';

-- Abandonado deixa de ser aberto. O indice da 0005 so muda se ainda nao tiver a coluna nova no
-- predicado, para a segunda aplicacao nao recriar nada.
do $$
begin
  if not exists (
      select 1
      from pg_catalog.pg_indexes i
      where i.schemaname = 'plataforma'
        and i.indexname = 'encerramentos_um_aberto_por_tenant_idx'
        and i.indexdef like '%abandonado_em IS NULL%') then
    drop index if exists plataforma.encerramentos_um_aberto_por_tenant_idx;
    create unique index encerramentos_um_aberto_por_tenant_idx
      on plataforma.encerramentos (tenant_id)
      where dossie_sha256 is null and excluido_em is null and abandonado_em is null;
  end if;
end
$$;

-- Encerramento abandonado nunca recebe dossie e sempre tem prazo de retencao. O prazo e de pelo menos 5
-- anos depois do abandono, o mesmo do CDC usado no dossie. A linha prova que o cancelamento foi
-- iniciado e desfeito, o que pode ser preciso numa acao de reparacao, e o prazo garante que os dados
-- pessoais copiados para ela, como o email do dono e os CNPJs, tenham data para sair pela purga.
do $$
begin
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'plataforma.encerramentos'::regclass
        and conname = 'encerramentos_abandono_check') then
    alter table plataforma.encerramentos add constraint encerramentos_abandono_check
      check (abandonado_em is null
             or (dossie_sha256 is null
                 and reter_ate is not null
                 and reter_ate >= abandonado_em + interval '5 years'));
  end if;
end
$$;

-- As datas do encerramento sao do banco. A policy de exclusao compara dossie_gerado_em com
-- situacao_desde e a purga usa reter_ate, que os checks medem a partir de dossie_gerado_em, criado_em ou
-- abandonado_em. Se o console escolhesse essas datas, um dossie antigo valeria para o cancelamento atual
-- e o prazo de retencao poderia vencer no dia seguinte.
-- clock_timestamp, e nao now, pela mesma razao de situacao_desde na 0005. Cancelar, gerar o dossie e
-- reativar na mesma transacao precisam de datas diferentes e na ordem real, e now seria a mesma para
-- todas. criado_em usa a mesma fonte para as datas da linha e a situacao_desde da conta seguirem a
-- mesma regua.
-- O abandono tambem grava o prazo minimo de retencao, para o dado pessoal ter data para sair.
-- Os triggers before da mesma tabela disparam em ordem alfabetica. encerramentos_protege vem antes deste,
-- entao a protecao confere os valores que o console mandou, e mudar a data de um encerramento congelado
-- e recusado em vez de ignorado. Os ramos que copiam o valor antigo deixam este trigger correto sozinho,
-- mesmo que a ordem mude.
create or replace function plataforma.encerramentos_registra_datas()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.criado_em := pg_catalog.clock_timestamp();
    new.abandonado_em := null;
    if new.dossie_sha256 is not null then
      new.dossie_gerado_em := pg_catalog.clock_timestamp();
    else
      new.dossie_gerado_em := null;
    end if;
    return new;
  end if;

  new.criado_em := old.criado_em;

  if old.dossie_sha256 is not null then
    new.dossie_gerado_em := old.dossie_gerado_em;
  elsif new.dossie_sha256 is not null then
    new.dossie_gerado_em := pg_catalog.clock_timestamp();
  else
    new.dossie_gerado_em := null;
  end if;

  if old.abandonado_em is not null then
    new.abandonado_em := old.abandonado_em;
  elsif new.abandonado_em is not null then
    new.abandonado_em := pg_catalog.clock_timestamp();
    new.reter_ate := greatest(
      coalesce(new.reter_ate, '-infinity'::timestamptz),
      new.abandonado_em + interval '5 years');
  end if;

  return new;
end
$$;

revoke execute on function plataforma.encerramentos_registra_datas() from public;

create or replace trigger encerramentos_registra_datas
  before insert or update on plataforma.encerramentos
  for each row execute function plataforma.encerramentos_registra_datas();

-- Mesma regra da 0005, com o abandono. O encerramento abandonado congela por inteiro, porque o abandono
-- so acontece uma vez e um dossie depois dele seria de um ciclo que ja terminou. Ele sai pela purga
-- depois do prazo, como o encerramento com dossie. Encerramento aberto continua sem sair.
create or replace function plataforma.encerramentos_protege()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if old.abandonado_em is not null then
      raise exception 'Encerramento abandonado nao aceita alteracao'
        using errcode = 'restrict_violation';
    end if;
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
    if (old.dossie_sha256 is not null or old.abandonado_em is not null)
       and old.reter_ate is not null
       and old.reter_ate <= pg_catalog.now() then
      return old;
    end if;
    raise exception 'Encerramento aberto ou ainda dentro do prazo de retencao'
      using errcode = 'restrict_violation';
  end if;

  raise exception 'Encerramentos nao aceitam %', tg_op
    using errcode = 'restrict_violation';
end
$$;

-- A conta que sai de cancelada antes do dossie deixa o encerramento do ciclo aberto. O banco marca o
-- abandono na propria mudanca de situacao, sem depender do console lembrar.
-- Sem SECURITY DEFINER porque so o console muda a situacao, e ele ja pode alterar encerramentos. Se
-- outro papel mudar a situacao sem acesso ao schema plataforma, a mudanca falha em vez de deixar o
-- encerramento aberto.
create or replace function app.tenants_abandona_encerramento()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  update plataforma.encerramentos e
    set abandonado_em = pg_catalog.clock_timestamp()
    where e.tenant_id = new.id
      and e.dossie_sha256 is null
      and e.excluido_em is null
      and e.abandonado_em is null;
  return null;
end
$$;

revoke execute on function app.tenants_abandona_encerramento() from public;

create or replace trigger tenants_abandona_encerramento
  after update of situacao on public.tenants
  for each row
  when (old.situacao = 'cancelado' and new.situacao <> 'cancelado')
  execute function app.tenants_abandona_encerramento();

-- ========== Auditoria

-- Acao de admin sempre tem autor. O trigger da 0005 preenche ator_user_id com o app.user_id quando o
-- console nao manda, e sem esse contexto o insert e recusado em vez de gravar uma acao anonima.
do $$
begin
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'plataforma.auditoria'::regclass
        and conname = 'auditoria_admin_ator_check') then
    alter table plataforma.auditoria add constraint auditoria_admin_ator_check
      check (ator_tipo <> 'admin' or ator_user_id is not null);
  end if;
end
$$;

-- TODO: a futura rotina de purga da auditoria precisa gravar a propria linha, com a acao
-- purga_executada, antes de apagar as linhas vencidas. Assim a tabela nunca fica vazia e o fim da
-- corrente continua sendo uma linha que existe. Uma purga que apagasse todas as linhas faria a proxima
-- insercao recomecar a posicao em 1 sem hash anterior, e ninguem distinguiria o recomeco de uma remocao
-- indevida.
