-- Correcoes da terceira revisao da fase 3. As migrations 0001 a 0006 ja estao aplicadas na homologacao e
-- nao se editam, entao tudo que muda nelas vem para ca.
-- NOTE: migrations e testes tem numeracao propria. Esta migration 0007 nao tem relacao com o teste
-- supabase/tests/0007_dono_sem_bypassrls.sql.

-- ========== Prazo de exportacao

-- O prazo de exportacao e do cancelamento atual. Sem esta regra, uma conta cancelada, reativada e
-- cancelada de novo podia ficar com o prazo do ciclo anterior, ja vencido, e sair na hora sem o cliente
-- ter tempo de baixar os XMLs. O prazo precisa ser igual ou posterior a situacao_desde, que o trigger
-- tenants_situacao_desde grava com clock_timestamp e o check ve ja preenchida, porque roda depois dos
-- triggers before.
-- NOTE: na mesma instrucao do cancelamento, now e o inicio da transacao e fica antes da situacao_desde,
-- entao cancelar ja com o prazo vencido e recusado. E de proposito. O cancelamento sempre promete um
-- prazo futuro, e a antecipacao, se o cliente pedir, e uma mudanca propria, registrada na auditoria.
-- Numa transacao posterior ao cancelamento, antecipar para now passa.
do $$
begin
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'public.tenants'::regclass
        and conname = 'tenants_cancelado_prazo_ciclo_check') then
    alter table public.tenants add constraint tenants_cancelado_prazo_ciclo_check
      check (situacao <> 'cancelado' or exportacao_prazo_ate >= situacao_desde);
  end if;
end
$$;

-- Mesma regra da 0005, e agora a conta que sai de cancelada perde o prazo de exportacao. O prazo so
-- tem sentido no ciclo em que foi prometido, e deixado na linha ele apareceria como prazo da conta
-- reativada e poderia ser reaproveitado calado num novo cancelamento. Sem ele, o novo cancelamento
-- esbarra no tenants_cancelado_prazo_check e o console precisa mandar prazo novo.
-- situacao_motivo continua na linha porque a conta suspensa tambem exige motivo e o check da 0005 so
-- olha o valor final.
create or replace function app.tenants_situacao_desde()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.situacao is distinct from old.situacao then
    new.situacao_desde := pg_catalog.clock_timestamp();
  else
    new.situacao_desde := old.situacao_desde;
  end if;

  if old.situacao = 'cancelado' and new.situacao is distinct from 'cancelado' then
    new.exportacao_prazo_ate := null;
  end if;

  return new;
end
$$;

revoke execute on function app.tenants_situacao_desde() from public;

-- Mesma regra da 0006, comparando o prazo com clock_timestamp em vez de now. situacao_desde e
-- dossie_gerado_em sao gravadas com clock_timestamp, e o prazo agora precisa ser igual ou posterior a
-- situacao_desde. Com now, o inicio da transacao, um prazo antecipado na mesma transacao do delete
-- nunca venceria, porque now fica antes de qualquer data gravada nela. Com clock_timestamp as tres
-- datas seguem a mesma regua, a hora real do delete. Numa transacao posterior a regra e a mesma de
-- antes, porque clock_timestamp nunca fica antes de now.
drop policy if exists tenants_plataforma_exclusao on public.tenants;
create policy tenants_plataforma_exclusao on public.tenants
  for delete
  to notadual_plataforma
  using (
    situacao = 'cancelado'
    and exportacao_prazo_ate <= pg_catalog.clock_timestamp()
    and exists (
      select 1
      from plataforma.encerramentos e
      where e.tenant_id = tenants.id
        and e.dossie_sha256 is not null
        and e.dossie_gerado_em >= tenants.situacao_desde
    )
  );

-- ========== Encerramentos

-- Exclusao registrada so em encerramento com dossie. A conta so sai com dossie do ciclo atual, entao um
-- encerramento aberto com excluido_em seria uma exclusao sem prova, e ainda sairia do indice de
-- encerramento aberto, liberando um segundo aberto na mesma conta. O check cobre insert e update.
do $$
begin
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'plataforma.encerramentos'::regclass
        and conname = 'encerramentos_exclusao_exige_dossie_check') then
    alter table plataforma.encerramentos add constraint encerramentos_exclusao_exige_dossie_check
      check (excluido_em is null or dossie_sha256 is not null);
  end if;
end
$$;

-- Mesma regra da 0006, e agora o banco tambem completa o prazo de retencao. O dossie recebe o maior
-- valor entre o prazo informado e 5 anos depois da data real dele, como ja acontece no abandono e na
-- auditoria. Antes o console precisava adivinhar a data que o banco gravaria e mandar o prazo com folga,
-- e o prazo exato era recusado. O insert sem dossie com prazo informado segue a mesma conta a partir da
-- criacao, que e de onde o encerramentos_reter_ate_check mede. Sem prazo informado e sem dossie a linha
-- continua sem prazo, porque encerramento aberto nao sai.
-- Na linha congelada o prazo nao muda aqui, porque ja foi gravado junto com o dossie.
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
      new.reter_ate := greatest(
        coalesce(new.reter_ate, '-infinity'::timestamptz),
        new.dossie_gerado_em + interval '5 years');
    else
      new.dossie_gerado_em := null;
      if new.reter_ate is not null then
        new.reter_ate := greatest(new.reter_ate, new.criado_em + interval '5 years');
      end if;
    end if;
    return new;
  end if;

  new.criado_em := old.criado_em;

  if old.dossie_sha256 is not null then
    new.dossie_gerado_em := old.dossie_gerado_em;
  elsif new.dossie_sha256 is not null then
    new.dossie_gerado_em := pg_catalog.clock_timestamp();
    new.reter_ate := greatest(
      coalesce(new.reter_ate, '-infinity'::timestamptz),
      new.dossie_gerado_em + interval '5 years');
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

-- ========== Auditoria

-- Duas acoes que o console ja precisa registrar e o check da 0004 recusava. A antecipacao do prazo de
-- exportacao a pedido do cliente, exigida pela policy de exclusao da 0006, e o abandono do encerramento
-- aberto, marcado pelo banco ou pelo console desde a 0006.
-- Check nao aceita create or replace. A definicao atual e conferida antes, para a segunda aplicacao
-- nao trocar nada. Mudar o check nao muda o hash de nenhuma linha.
do $$
declare
  definicao text;
begin
  select pg_catalog.pg_get_constraintdef(c.oid) into definicao
  from pg_catalog.pg_constraint c
  where c.conrelid = 'plataforma.auditoria'::regclass
    and c.conname = 'auditoria_acao_check';

  if definicao is null
     or pg_catalog.strpos(definicao, '''exportacao_prazo_antecipado''') = 0
     or pg_catalog.strpos(definicao, '''encerramento_abandonado''') = 0 then
    alter table plataforma.auditoria drop constraint if exists auditoria_acao_check;
    alter table plataforma.auditoria add constraint auditoria_acao_check check (acao in (
      'conta_suspensa', 'conta_reativada', 'conta_cancelada', 'dossie_gerado', 'conta_excluida',
      'purga_executada', 'aviso_enviado', 'exportacao_prazo_antecipado', 'encerramento_abandonado'));
  end if;
end
$$;

-- TODO: a futura rotina de purga da auditoria completa o TODO da 0006 com estas regras. Ela so apaga do
-- comeco da corrente, pela posicao, ate a primeira linha que ainda nao venceu, e nunca abre buraco no
-- meio, porque uma linha vencida depois de uma que ainda vale fica ate a anterior vencer tambem. Antes
-- de apagar ela grava a propria linha, com a acao purga_executada, e registra em alvo a posicao e o hash
-- da ultima linha apagada. Essa linha vira a ancora da conferencia, que passa a comecar na primeira
-- linha que sobrou e confere que o hash anterior dela e o hash registrado na purga.
