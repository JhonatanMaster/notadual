-- Correcoes da revisao da fase 3. As migrations 0001 a 0004 ja estao aplicadas na homologacao e nao se
-- editam, entao tudo que muda nelas vem para ca.

-- ========== Dono obrigatorio

-- Toda conta tem sempre exatamente um dono. O indice parcial da 0002 garante no maximo um, e a trava
-- deixa o proprio dono sair ou se rebaixar. Sem esta checagem a conta ficaria sem dono, e sem dono a
-- trava libera qualquer membro para se promover. Conta sem nenhum membro tambem e recusada, porque
-- nela quem tivesse o contexto entraria como primeiro dono.
-- A checagem e adiada para o commit por dois motivos. Criar a conta e o dono acontece em duas
-- instrucoes da mesma transacao. E transferir a propriedade passa por um instante sem dono, em que o
-- dono se rebaixa primeiro e promove o outro depois. A ordem contraria esbarra no indice unico, que
-- nao pode ser adiado.
-- O mesmo trigger roda na criacao do tenant e em toda mudanca de membro. Tenant que nao existe mais
-- fica de fora para a cascata da exclusao da conta continuar funcionando.
-- SECURITY DEFINER porque no commit a RLS de quem disparou poderia esconder o tenant, por exemplo se
-- app.tenant_id mudou no meio da transacao, e a checagem passaria calada. O dono da funcao e o postgres,
-- que ignora a RLS por ser superusuario no Postgres puro e por ter BYPASSRLS no Supabase.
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

-- Constraint trigger nao aceita create or replace, entao o drop antes mantem a migration idempotente.
-- Em tenants so a criacao dispara, porque o id da conta nao muda.
drop trigger if exists tenant_membros_exige_dono on public.tenant_membros;
create constraint trigger tenant_membros_exige_dono
  after insert or update or delete on public.tenant_membros
  deferrable initially deferred
  for each row execute function app.conta_exige_dono();

drop trigger if exists tenants_exige_dono on public.tenants;
create constraint trigger tenants_exige_dono
  after insert on public.tenants
  deferrable initially deferred
  for each row execute function app.conta_exige_dono();

-- ========== Situacao da conta

-- Conta suspensa ou cancelada precisa dizer o motivo, que vai para o aviso ao cliente e para o dossie.
-- A UF segue o formato da tabela do IBGE, duas letras maiusculas.
do $$
begin
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'public.tenants'::regclass
        and conname = 'tenants_situacao_motivo_obrigatorio_check') then
    alter table public.tenants add constraint tenants_situacao_motivo_obrigatorio_check
      check (situacao not in ('suspenso', 'cancelado') or situacao_motivo is not null);
  end if;
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'public.empresas'::regclass
        and conname = 'empresas_uf_check') then
    alter table public.empresas add constraint empresas_uf_check
      check (uf ~ '^[A-Z]{2}$');
  end if;
end
$$;

-- situacao_desde passa a ser do banco. A policy de exclusao compara a data do dossie com ela, entao se
-- o console pudesse escolher a data, bastaria voltar o valor para antes de um dossie antigo. Por isso
-- o valor manda do console e ignorado e a data so muda quando a situacao muda.
-- clock_timestamp, e nao now, para cancelar, reativar e cancelar de novo na mesma transacao gerar
-- datas diferentes. Com now as tres teriam a mesma data e um dossie gerado no meio continuaria valendo.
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
  return new;
end
$$;

revoke execute on function app.tenants_situacao_desde() from public;

create or replace trigger tenants_situacao_desde
  before update on public.tenants
  for each row execute function app.tenants_situacao_desde();

-- O dossie precisa ser do cancelamento atual. Um dossie gerado antes de uma reativacao nao prova que o
-- cliente foi avisado do cancelamento seguinte.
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
        and e.dossie_gerado_em >= tenants.situacao_desde
    )
  );

-- ========== Encerramentos

-- Um encerramento por ciclo de cancelamento, e nao mais um por conta. Com o unique de tenant_id da 0004,
-- uma conta cancelada, reativada e cancelada de novo nao conseguia registrar o segundo cancelamento,
-- porque a linha do primeiro congela depois do dossie e so sai pela purga, 5 anos depois. Os
-- encerramentos antigos ficam como prova do ciclo deles.
-- Aberto e o encerramento sem dossie e sem exclusao registrada. O indice parcial deixa no maximo um
-- aberto por conta, para dois cancelamentos simultaneos nao gerarem dois dossies do mesmo ciclo.
-- O indice comum atende a policy de exclusao, que procura o dossie mais novo da conta.
alter table plataforma.encerramentos drop constraint if exists encerramentos_tenant_id_key;

create unique index if not exists encerramentos_um_aberto_por_tenant_idx
  on plataforma.encerramentos (tenant_id)
  where dossie_sha256 is null and excluido_em is null;

create index if not exists encerramentos_tenant_id_dossie_gerado_em_idx
  on plataforma.encerramentos (tenant_id, dossie_gerado_em);

comment on table plataforma.encerramentos is
  'Encerramentos das contas, um por ciclo de cancelamento, com dossie e prazo de retencao. Sobrevive a exclusao do tenant.';

-- O dossie so vale com data e prazo de retencao, e o prazo nunca fica abaixo dos 5 anos do CDC,
-- contados do dossie ou, antes dele, da criacao da linha.
do $$
begin
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'plataforma.encerramentos'::regclass
        and conname = 'encerramentos_dossie_completo_check') then
    alter table plataforma.encerramentos add constraint encerramentos_dossie_completo_check
      check (dossie_sha256 is null or (dossie_gerado_em is not null and reter_ate is not null));
  end if;
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'plataforma.encerramentos'::regclass
        and conname = 'encerramentos_reter_ate_check') then
    alter table plataforma.encerramentos add constraint encerramentos_reter_ate_check
      check (reter_ate is null
             or reter_ate >= coalesce(dossie_gerado_em, criado_em) + interval '5 years');
  end if;
end
$$;

-- Mesma regra da 0004, com uma condicao a mais no delete. Encerramento sem dossie nao sai nem com o
-- prazo vencido, porque sem dossie nao ha prova do encerramento para guardar.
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
    if old.dossie_sha256 is not null
       and old.reter_ate is not null
       and old.reter_ate <= pg_catalog.now() then
      return old;
    end if;
    raise exception 'Encerramento sem dossie ou ainda dentro do prazo de retencao'
      using errcode = 'restrict_violation';
  end if;

  raise exception 'Encerramentos nao aceitam %', tg_op
    using errcode = 'restrict_violation';
end
$$;

-- ========== Auditoria

-- NOTE: o comentario da 0004 que diz que nada altera a auditoria, nem o dono da tabela, promete demais.
-- Nenhum papel do NotaDual altera ou apaga linha antes do prazo, e o dono da tabela tambem esbarra nos
-- triggers enquanto eles estiverem ligados. Mas o dono pode desligar um trigger e apagar as ultimas
-- linhas, e o hash encadeado so detecta mudanca no meio da corrente, nao a remocao do fim.
-- TODO: ancorar o ultimo hash fora do banco, no dossie ou num log externo, para detectar truncamento do
-- fim da corrente. Fica para uma fase futura.

-- A ordem da corrente dependia de ocorrido_em, que vem do relogio do servidor. Um ajuste de relogio
-- para tras faria a linha nova parecer antiga e o trigger encadearia na linha errada. A posicao e um
-- contador preenchido depois da trava, que nao depende do relogio.
-- Se a tabela ja tiver linhas, elas recebem a posicao pela ordem antiga. O trigger de protecao fica
-- desligado so durante esse preenchimento, porque ele recusa qualquer update.
alter table plataforma.auditoria add column if not exists posicao bigint;

do $$
begin
  if exists (select 1 from plataforma.auditoria where posicao is null) then
    alter table plataforma.auditoria disable trigger auditoria_protege;
    update plataforma.auditoria a
      set posicao = o.posicao
      from (
        select x.id, pg_catalog.row_number() over (order by x.ocorrido_em, x.id) as posicao
        from plataforma.auditoria x
      ) o
      where o.id = a.id;
    alter table plataforma.auditoria enable trigger auditoria_protege;
  end if;
end
$$;

alter table plataforma.auditoria alter column posicao set not null;

do $$
begin
  if not exists (
      select 1 from pg_catalog.pg_constraint
      where conrelid = 'plataforma.auditoria'::regclass
        and conname = 'auditoria_posicao_key') then
    alter table plataforma.auditoria add constraint auditoria_posicao_key unique (posicao);
  end if;
end
$$;

comment on column plataforma.auditoria.posicao is
  'Ordem da corrente de hashes, preenchida pelo banco. Tambem e a ordem da linha do tempo do console.';

-- O indice do unique de posicao atende a corrente e a linha do tempo, entao o indice por data sobra.
drop index if exists plataforma.auditoria_ocorrido_em_id_idx;

-- NOTE: a posicao fica fora de plataforma.auditoria_calcular_hash de proposito. Incluir mudaria o hash
-- de linhas que ja existissem e a conferencia delas quebraria. Fora do hash ela nao enfraquece a
-- prova, porque cada hash ja inclui o hash anterior. Trocar a posicao de duas linhas faz a conferencia
-- pela posicao achar elos que nao batem.

-- Mesma regra da 0004, com tres mudancas.
-- A posicao e o ultimo hash vem da maior posicao, lidos depois da trava.
-- reter_ate pega o maior valor entre o informado e o minimo de 5 anos. Antes, quem informava
-- exatamente now mais 5 anos era recusado, porque ocorrido_em e lido depois da trava e fica um pouco
-- maior que now.
-- Acao de admin sem ator recebe o usuario do contexto, para nenhuma acao do console ficar sem autor.
-- notadual_plataforma ja tem execucao em app.usuario_atual.
create or replace function plataforma.auditoria_encadear()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  ultimo_hash text;
  ultima_posicao bigint;
begin
  if pg_catalog.current_setting('transaction_isolation') <> 'read committed' then
    raise exception 'A auditoria da plataforma so aceita insercao em read committed'
      using errcode = 'object_not_in_prerequisite_state';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(7271001);

  new.ocorrido_em := pg_catalog.clock_timestamp();
  new.reter_ate := greatest(
    coalesce(new.reter_ate, '-infinity'::timestamptz),
    new.ocorrido_em + interval '5 years');

  if new.ator_user_id is null and new.ator_tipo = 'admin' then
    new.ator_user_id := app.usuario_atual();
  end if;

  select a.hash, a.posicao into ultimo_hash, ultima_posicao
  from plataforma.auditoria a
  order by a.posicao desc
  limit 1;

  new.posicao := coalesce(ultima_posicao, 0) + 1;
  new.hash_anterior := ultimo_hash;
  new.hash := plataforma.auditoria_calcular_hash(new);
  return new;
end
$$;
