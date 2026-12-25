--
-- PostgreSQL database dump
--



SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: app; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA app;


--
-- Name: plataforma; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA plataforma;


--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA public;


--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- Name: conta_exige_dono(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.conta_exige_dono() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: tenant_atual(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.tenant_atual() RETURNS uuid
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
  select nullif(pg_catalog.current_setting('app.tenant_id', true), '')::uuid
$$;


--
-- Name: tenant_membros_protege_dono(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.tenant_membros_protege_dono() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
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


--
-- Name: tenants_abandona_encerramento(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.tenants_abandona_encerramento() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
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


--
-- Name: tenants_situacao_desde(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.tenants_situacao_desde() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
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


--
-- Name: tocar_atualizado_em(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.tocar_atualizado_em() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
begin
  new.atualizado_em := pg_catalog.now();
  return new;
end
$$;


--
-- Name: usuario_atual(); Type: FUNCTION; Schema: app; Owner: -
--

CREATE FUNCTION app.usuario_atual() RETURNS uuid
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
  select nullif(pg_catalog.current_setting('app.user_id', true), '')::uuid
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: auditoria; Type: TABLE; Schema: plataforma; Owner: -
--

CREATE TABLE plataforma.auditoria (
    id bigint NOT NULL,
    ocorrido_em timestamp with time zone DEFAULT now() NOT NULL,
    ator_user_id uuid,
    ator_tipo text NOT NULL,
    acao text NOT NULL,
    tenant_id uuid,
    alvo jsonb,
    motivo text,
    ip inet,
    hash_anterior text,
    hash text NOT NULL,
    reter_ate timestamp with time zone NOT NULL,
    posicao bigint NOT NULL,
    CONSTRAINT auditoria_acao_check CHECK ((acao = ANY (ARRAY['conta_suspensa'::text, 'conta_reativada'::text, 'conta_cancelada'::text, 'dossie_gerado'::text, 'conta_excluida'::text, 'purga_executada'::text, 'aviso_enviado'::text, 'exportacao_prazo_antecipado'::text, 'encerramento_abandonado'::text]))),
    CONSTRAINT auditoria_admin_ator_check CHECK (((ator_tipo <> 'admin'::text) OR (ator_user_id IS NOT NULL))),
    CONSTRAINT auditoria_ator_tipo_check CHECK ((ator_tipo = ANY (ARRAY['admin'::text, 'sistema'::text, 'dono'::text]))),
    CONSTRAINT auditoria_hash_anterior_check CHECK ((hash_anterior ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT auditoria_hash_check CHECK ((hash ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT auditoria_reter_ate_check CHECK ((reter_ate >= (ocorrido_em + '5 years'::interval)))
);

ALTER TABLE ONLY plataforma.auditoria FORCE ROW LEVEL SECURITY;


--
-- Name: TABLE auditoria; Type: COMMENT; Schema: plataforma; Owner: -
--

COMMENT ON TABLE plataforma.auditoria IS 'Acoes do console da plataforma e das rotinas de encerramento. So insercao, com hash encadeado.';


--
-- Name: COLUMN auditoria.posicao; Type: COMMENT; Schema: plataforma; Owner: -
--

COMMENT ON COLUMN plataforma.auditoria.posicao IS 'Ordem da corrente de hashes, preenchida pelo banco. Tambem e a ordem da linha do tempo do console.';


--
-- Name: auditoria_calcular_hash(plataforma.auditoria); Type: FUNCTION; Schema: plataforma; Owner: -
--

CREATE FUNCTION plataforma.auditoria_calcular_hash(a plataforma.auditoria) RETURNS text
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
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


--
-- Name: auditoria_encadear(); Type: FUNCTION; Schema: plataforma; Owner: -
--

CREATE FUNCTION plataforma.auditoria_encadear() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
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


--
-- Name: auditoria_protege(); Type: FUNCTION; Schema: plataforma; Owner: -
--

CREATE FUNCTION plataforma.auditoria_protege() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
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


--
-- Name: encerramentos_protege(); Type: FUNCTION; Schema: plataforma; Owner: -
--

CREATE FUNCTION plataforma.encerramentos_protege() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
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


--
-- Name: encerramentos_registra_datas(); Type: FUNCTION; Schema: plataforma; Owner: -
--

CREATE FUNCTION plataforma.encerramentos_registra_datas() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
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


--
-- Name: auditoria_id_seq; Type: SEQUENCE; Schema: plataforma; Owner: -
--

ALTER TABLE plataforma.auditoria ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME plataforma.auditoria_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: encerramentos; Type: TABLE; Schema: plataforma; Owner: -
--

CREATE TABLE plataforma.encerramentos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    tenant_nome text,
    cnpjs text[],
    dono_user_id uuid,
    dono_email text,
    contrato_ref text,
    motivo text,
    solicitado_por uuid,
    solicitado_em timestamp with time zone,
    cancelado_em timestamp with time zone,
    excluido_em timestamp with time zone,
    avisos jsonb,
    exportacao_resumo jsonb,
    contagens jsonb,
    dossie_path text,
    dossie_sha256 text,
    dossie_gerado_em timestamp with time zone,
    reter_ate timestamp with time zone,
    criado_em timestamp with time zone DEFAULT now() NOT NULL,
    abandonado_em timestamp with time zone,
    CONSTRAINT encerramentos_abandono_check CHECK (((abandonado_em IS NULL) OR ((dossie_sha256 IS NULL) AND (reter_ate IS NOT NULL) AND (reter_ate >= (abandonado_em + '5 years'::interval))))),
    CONSTRAINT encerramentos_dossie_completo_check CHECK (((dossie_sha256 IS NULL) OR ((dossie_gerado_em IS NOT NULL) AND (reter_ate IS NOT NULL)))),
    CONSTRAINT encerramentos_dossie_sha256_check CHECK ((dossie_sha256 ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT encerramentos_exclusao_exige_dossie_check CHECK (((excluido_em IS NULL) OR (dossie_sha256 IS NOT NULL))),
    CONSTRAINT encerramentos_reter_ate_check CHECK (((reter_ate IS NULL) OR (reter_ate >= (COALESCE(dossie_gerado_em, criado_em) + '5 years'::interval))))
);

ALTER TABLE ONLY plataforma.encerramentos FORCE ROW LEVEL SECURITY;


--
-- Name: TABLE encerramentos; Type: COMMENT; Schema: plataforma; Owner: -
--

COMMENT ON TABLE plataforma.encerramentos IS 'Encerramentos das contas, um por ciclo de cancelamento, com dossie e prazo de retencao. Sobrevive a exclusao do tenant.';


--
-- Name: COLUMN encerramentos.abandonado_em; Type: COMMENT; Schema: plataforma; Owner: -
--

COMMENT ON COLUMN plataforma.encerramentos.abandonado_em IS 'Quando o encerramento sem dossie foi abandonado, pela reativacao da conta ou pelo console. Preenchida pelo banco.';


--
-- Name: empresas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.empresas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    cnpj character(14) NOT NULL,
    razao_social text NOT NULL,
    ie text,
    uf character(2),
    cmun character(7),
    criado_em timestamp with time zone DEFAULT now() NOT NULL,
    atualizado_em timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT empresas_cmun_check CHECK ((cmun ~ '^[0-9]{7}$'::text)),
    CONSTRAINT empresas_cnpj_check CHECK ((cnpj ~ '^[0-9A-Z]{12}[0-9]{2}$'::text)),
    CONSTRAINT empresas_uf_check CHECK ((uf ~ '^[A-Z]{2}$'::text))
);

ALTER TABLE ONLY public.empresas FORCE ROW LEVEL SECURITY;


--
-- Name: TABLE empresas; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.empresas IS 'Empresas emitentes de NFe e NFCe de cada tenant.';


--
-- Name: tenant_membros; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenant_membros (
    tenant_id uuid NOT NULL,
    user_id uuid NOT NULL,
    papeis text[] NOT NULL,
    convidado_por uuid,
    criado_em timestamp with time zone DEFAULT now() NOT NULL,
    atualizado_em timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT tenant_membros_dono_sozinho_check CHECK (((NOT ('dono'::text = ANY (papeis))) OR (cardinality(papeis) = 1))),
    CONSTRAINT tenant_membros_papeis_quantidade_check CHECK (((cardinality(papeis) >= 1) AND (cardinality(papeis) <= 8))),
    CONSTRAINT tenant_membros_papeis_validos_check CHECK ((papeis <@ ARRAY['dono'::text, 'gestor'::text, 'emissor'::text, 'caixa'::text, 'vendedor'::text, 'comercial'::text, 'recebimento'::text, 'contador'::text]))
);

ALTER TABLE ONLY public.tenant_membros FORCE ROW LEVEL SECURITY;


--
-- Name: TABLE tenant_membros; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.tenant_membros IS 'Usuarios do Auth associados a um tenant, com os papeis de cada um.';


--
-- Name: tenants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    nome text NOT NULL,
    situacao text DEFAULT 'ativo'::text NOT NULL,
    situacao_motivo text,
    situacao_desde timestamp with time zone DEFAULT now() NOT NULL,
    exportacao_prazo_ate timestamp with time zone,
    criado_em timestamp with time zone DEFAULT now() NOT NULL,
    atualizado_em timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT tenants_cancelado_prazo_check CHECK (((situacao <> 'cancelado'::text) OR (exportacao_prazo_ate IS NOT NULL))),
    CONSTRAINT tenants_cancelado_prazo_ciclo_check CHECK (((situacao <> 'cancelado'::text) OR (exportacao_prazo_ate >= situacao_desde))),
    CONSTRAINT tenants_situacao_check CHECK ((situacao = ANY (ARRAY['ativo'::text, 'suspenso'::text, 'cancelado'::text]))),
    CONSTRAINT tenants_situacao_motivo_check CHECK ((situacao_motivo = ANY (ARRAY['inadimplencia'::text, 'contrato_encerrado'::text, 'pedido_cliente'::text, 'outro'::text]))),
    CONSTRAINT tenants_situacao_motivo_obrigatorio_check CHECK (((situacao <> ALL (ARRAY['suspenso'::text, 'cancelado'::text])) OR (situacao_motivo IS NOT NULL)))
);

ALTER TABLE ONLY public.tenants FORCE ROW LEVEL SECURITY;


--
-- Name: TABLE tenants; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.tenants IS 'Conta do cliente no NotaDual. Toda tabela de negocio aponta para ela por tenant_id.';


--
-- Name: auditoria auditoria_hash_anterior_key; Type: CONSTRAINT; Schema: plataforma; Owner: -
--

ALTER TABLE ONLY plataforma.auditoria
    ADD CONSTRAINT auditoria_hash_anterior_key UNIQUE (hash_anterior);


--
-- Name: auditoria auditoria_pkey; Type: CONSTRAINT; Schema: plataforma; Owner: -
--

ALTER TABLE ONLY plataforma.auditoria
    ADD CONSTRAINT auditoria_pkey PRIMARY KEY (id);


--
-- Name: auditoria auditoria_posicao_key; Type: CONSTRAINT; Schema: plataforma; Owner: -
--

ALTER TABLE ONLY plataforma.auditoria
    ADD CONSTRAINT auditoria_posicao_key UNIQUE (posicao);


--
-- Name: encerramentos encerramentos_pkey; Type: CONSTRAINT; Schema: plataforma; Owner: -
--

ALTER TABLE ONLY plataforma.encerramentos
    ADD CONSTRAINT encerramentos_pkey PRIMARY KEY (id);


--
-- Name: empresas empresas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.empresas
    ADD CONSTRAINT empresas_pkey PRIMARY KEY (id);


--
-- Name: empresas empresas_tenant_id_cnpj_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.empresas
    ADD CONSTRAINT empresas_tenant_id_cnpj_key UNIQUE (tenant_id, cnpj);


--
-- Name: empresas empresas_tenant_id_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.empresas
    ADD CONSTRAINT empresas_tenant_id_id_key UNIQUE (tenant_id, id);


--
-- Name: tenant_membros tenant_membros_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_membros
    ADD CONSTRAINT tenant_membros_pkey PRIMARY KEY (tenant_id, user_id);


--
-- Name: tenants tenants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);


--
-- Name: encerramentos_tenant_id_dossie_gerado_em_idx; Type: INDEX; Schema: plataforma; Owner: -
--

CREATE INDEX encerramentos_tenant_id_dossie_gerado_em_idx ON plataforma.encerramentos USING btree (tenant_id, dossie_gerado_em);


--
-- Name: encerramentos_um_aberto_por_tenant_idx; Type: INDEX; Schema: plataforma; Owner: -
--

CREATE UNIQUE INDEX encerramentos_um_aberto_por_tenant_idx ON plataforma.encerramentos USING btree (tenant_id) WHERE ((dossie_sha256 IS NULL) AND (excluido_em IS NULL) AND (abandonado_em IS NULL));


--
-- Name: tenant_membros_um_dono_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX tenant_membros_um_dono_idx ON public.tenant_membros USING btree (tenant_id) WHERE ('dono'::text = ANY (papeis));


--
-- Name: tenant_membros_user_id_tenant_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX tenant_membros_user_id_tenant_id_idx ON public.tenant_membros USING btree (user_id, tenant_id);


--
-- Name: auditoria auditoria_encadear; Type: TRIGGER; Schema: plataforma; Owner: -
--

CREATE TRIGGER auditoria_encadear BEFORE INSERT ON plataforma.auditoria FOR EACH ROW EXECUTE FUNCTION plataforma.auditoria_encadear();


--
-- Name: auditoria auditoria_protege; Type: TRIGGER; Schema: plataforma; Owner: -
--

CREATE TRIGGER auditoria_protege BEFORE DELETE OR UPDATE ON plataforma.auditoria FOR EACH ROW EXECUTE FUNCTION plataforma.auditoria_protege();


--
-- Name: auditoria auditoria_protege_truncate; Type: TRIGGER; Schema: plataforma; Owner: -
--

CREATE TRIGGER auditoria_protege_truncate BEFORE TRUNCATE ON plataforma.auditoria FOR EACH STATEMENT EXECUTE FUNCTION plataforma.auditoria_protege();


--
-- Name: encerramentos encerramentos_protege; Type: TRIGGER; Schema: plataforma; Owner: -
--

CREATE TRIGGER encerramentos_protege BEFORE DELETE OR UPDATE ON plataforma.encerramentos FOR EACH ROW EXECUTE FUNCTION plataforma.encerramentos_protege();


--
-- Name: encerramentos encerramentos_protege_truncate; Type: TRIGGER; Schema: plataforma; Owner: -
--

CREATE TRIGGER encerramentos_protege_truncate BEFORE TRUNCATE ON plataforma.encerramentos FOR EACH STATEMENT EXECUTE FUNCTION plataforma.encerramentos_protege();


--
-- Name: encerramentos encerramentos_registra_datas; Type: TRIGGER; Schema: plataforma; Owner: -
--

CREATE TRIGGER encerramentos_registra_datas BEFORE INSERT OR UPDATE ON plataforma.encerramentos FOR EACH ROW EXECUTE FUNCTION plataforma.encerramentos_registra_datas();


--
-- Name: empresas empresas_atualizado_em; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER empresas_atualizado_em BEFORE UPDATE ON public.empresas FOR EACH ROW EXECUTE FUNCTION app.tocar_atualizado_em();


--
-- Name: tenant_membros tenant_membros_atualizado_em; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_membros_atualizado_em BEFORE UPDATE ON public.tenant_membros FOR EACH ROW EXECUTE FUNCTION app.tocar_atualizado_em();


--
-- Name: tenant_membros tenant_membros_exige_dono; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER tenant_membros_exige_dono AFTER INSERT OR DELETE OR UPDATE ON public.tenant_membros DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION app.conta_exige_dono();


--
-- Name: tenant_membros tenant_membros_protege_dono; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_membros_protege_dono BEFORE INSERT OR DELETE OR UPDATE ON public.tenant_membros FOR EACH ROW EXECUTE FUNCTION app.tenant_membros_protege_dono();


--
-- Name: tenants tenants_abandona_encerramento; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenants_abandona_encerramento AFTER UPDATE OF situacao ON public.tenants FOR EACH ROW WHEN (((old.situacao = 'cancelado'::text) AND (new.situacao <> 'cancelado'::text))) EXECUTE FUNCTION app.tenants_abandona_encerramento();


--
-- Name: tenants tenants_atualizado_em; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenants_atualizado_em BEFORE UPDATE ON public.tenants FOR EACH ROW EXECUTE FUNCTION app.tocar_atualizado_em();


--
-- Name: tenants tenants_exige_dono; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER tenants_exige_dono AFTER INSERT ON public.tenants DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION app.conta_exige_dono();


--
-- Name: tenants tenants_situacao_desde; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenants_situacao_desde BEFORE UPDATE ON public.tenants FOR EACH ROW EXECUTE FUNCTION app.tenants_situacao_desde();


--
-- Name: empresas empresas_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.empresas
    ADD CONSTRAINT empresas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: tenant_membros tenant_membros_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_membros
    ADD CONSTRAINT tenant_membros_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: auditoria; Type: ROW SECURITY; Schema: plataforma; Owner: -
--

ALTER TABLE plataforma.auditoria ENABLE ROW LEVEL SECURITY;

--
-- Name: auditoria auditoria_plataforma_leitura; Type: POLICY; Schema: plataforma; Owner: -
--

CREATE POLICY auditoria_plataforma_leitura ON plataforma.auditoria FOR SELECT TO notadual_plataforma USING (true);


--
-- Name: auditoria auditoria_plataforma_purga; Type: POLICY; Schema: plataforma; Owner: -
--

CREATE POLICY auditoria_plataforma_purga ON plataforma.auditoria FOR DELETE TO notadual_plataforma USING (true);


--
-- Name: auditoria auditoria_plataforma_registro; Type: POLICY; Schema: plataforma; Owner: -
--

CREATE POLICY auditoria_plataforma_registro ON plataforma.auditoria FOR INSERT TO notadual_plataforma WITH CHECK (true);


--
-- Name: encerramentos; Type: ROW SECURITY; Schema: plataforma; Owner: -
--

ALTER TABLE plataforma.encerramentos ENABLE ROW LEVEL SECURITY;

--
-- Name: encerramentos encerramentos_plataforma; Type: POLICY; Schema: plataforma; Owner: -
--

CREATE POLICY encerramentos_plataforma ON plataforma.encerramentos TO notadual_plataforma USING (true) WITH CHECK (true);


--
-- Name: empresas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.empresas ENABLE ROW LEVEL SECURITY;

--
-- Name: empresas empresas_plataforma_leitura; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY empresas_plataforma_leitura ON public.empresas FOR SELECT TO notadual_plataforma USING (true);


--
-- Name: empresas empresas_tenant; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY empresas_tenant ON public.empresas TO notadual_app USING ((tenant_id = ( SELECT app.tenant_atual() AS tenant_atual))) WITH CHECK ((tenant_id = ( SELECT app.tenant_atual() AS tenant_atual)));


--
-- Name: tenant_membros; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tenant_membros ENABLE ROW LEVEL SECURITY;

--
-- Name: tenant_membros tenant_membros_plataforma_leitura; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_membros_plataforma_leitura ON public.tenant_membros FOR SELECT TO notadual_plataforma USING (true);


--
-- Name: tenant_membros tenant_membros_tenant; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_membros_tenant ON public.tenant_membros TO notadual_app USING ((tenant_id = ( SELECT app.tenant_atual() AS tenant_atual))) WITH CHECK ((tenant_id = ( SELECT app.tenant_atual() AS tenant_atual)));


--
-- Name: tenants; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;

--
-- Name: tenants tenants_plataforma_exclusao; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenants_plataforma_exclusao ON public.tenants FOR DELETE TO notadual_plataforma USING (((situacao = 'cancelado'::text) AND (exportacao_prazo_ate <= clock_timestamp()) AND (EXISTS ( SELECT 1
   FROM plataforma.encerramentos e
  WHERE ((e.tenant_id = tenants.id) AND (e.dossie_sha256 IS NOT NULL) AND (e.dossie_gerado_em >= tenants.situacao_desde))))));


--
-- Name: tenants tenants_plataforma_leitura; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenants_plataforma_leitura ON public.tenants FOR SELECT TO notadual_plataforma USING (true);


--
-- Name: tenants tenants_plataforma_situacao; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenants_plataforma_situacao ON public.tenants FOR UPDATE TO notadual_plataforma USING (true) WITH CHECK (true);


--
-- Name: tenants tenants_tenant; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenants_tenant ON public.tenants TO notadual_app USING ((id = ( SELECT app.tenant_atual() AS tenant_atual))) WITH CHECK ((id = ( SELECT app.tenant_atual() AS tenant_atual)));


--
-- Name: SCHEMA app; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA app TO notadual_app;
GRANT USAGE ON SCHEMA app TO notadual_plataforma;


--
-- Name: SCHEMA plataforma; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA plataforma TO notadual_plataforma;


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA public TO notadual_app;
GRANT USAGE ON SCHEMA public TO notadual_plataforma;


--
-- Name: FUNCTION conta_exige_dono(); Type: ACL; Schema: app; Owner: -
--

REVOKE ALL ON FUNCTION app.conta_exige_dono() FROM PUBLIC;


--
-- Name: FUNCTION tenant_atual(); Type: ACL; Schema: app; Owner: -
--

REVOKE ALL ON FUNCTION app.tenant_atual() FROM PUBLIC;
GRANT ALL ON FUNCTION app.tenant_atual() TO notadual_app;


--
-- Name: FUNCTION tenant_membros_protege_dono(); Type: ACL; Schema: app; Owner: -
--

REVOKE ALL ON FUNCTION app.tenant_membros_protege_dono() FROM PUBLIC;


--
-- Name: FUNCTION tenants_abandona_encerramento(); Type: ACL; Schema: app; Owner: -
--

REVOKE ALL ON FUNCTION app.tenants_abandona_encerramento() FROM PUBLIC;


--
-- Name: FUNCTION tenants_situacao_desde(); Type: ACL; Schema: app; Owner: -
--

REVOKE ALL ON FUNCTION app.tenants_situacao_desde() FROM PUBLIC;


--
-- Name: FUNCTION tocar_atualizado_em(); Type: ACL; Schema: app; Owner: -
--

REVOKE ALL ON FUNCTION app.tocar_atualizado_em() FROM PUBLIC;


--
-- Name: FUNCTION usuario_atual(); Type: ACL; Schema: app; Owner: -
--

REVOKE ALL ON FUNCTION app.usuario_atual() FROM PUBLIC;
GRANT ALL ON FUNCTION app.usuario_atual() TO notadual_app;
GRANT ALL ON FUNCTION app.usuario_atual() TO notadual_plataforma;


--
-- Name: TABLE auditoria; Type: ACL; Schema: plataforma; Owner: -
--

GRANT SELECT,DELETE ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.ator_user_id; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(ator_user_id) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.ator_tipo; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(ator_tipo) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.acao; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(acao) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.tenant_id; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(tenant_id) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.alvo; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(alvo) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.motivo; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(motivo) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.ip; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(ip) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: COLUMN auditoria.reter_ate; Type: ACL; Schema: plataforma; Owner: -
--

GRANT INSERT(reter_ate) ON TABLE plataforma.auditoria TO notadual_plataforma;


--
-- Name: FUNCTION auditoria_calcular_hash(a plataforma.auditoria); Type: ACL; Schema: plataforma; Owner: -
--

REVOKE ALL ON FUNCTION plataforma.auditoria_calcular_hash(a plataforma.auditoria) FROM PUBLIC;
GRANT ALL ON FUNCTION plataforma.auditoria_calcular_hash(a plataforma.auditoria) TO notadual_plataforma;


--
-- Name: FUNCTION auditoria_encadear(); Type: ACL; Schema: plataforma; Owner: -
--

REVOKE ALL ON FUNCTION plataforma.auditoria_encadear() FROM PUBLIC;


--
-- Name: FUNCTION auditoria_protege(); Type: ACL; Schema: plataforma; Owner: -
--

REVOKE ALL ON FUNCTION plataforma.auditoria_protege() FROM PUBLIC;


--
-- Name: FUNCTION encerramentos_protege(); Type: ACL; Schema: plataforma; Owner: -
--

REVOKE ALL ON FUNCTION plataforma.encerramentos_protege() FROM PUBLIC;


--
-- Name: FUNCTION encerramentos_registra_datas(); Type: ACL; Schema: plataforma; Owner: -
--

REVOKE ALL ON FUNCTION plataforma.encerramentos_registra_datas() FROM PUBLIC;


--
-- Name: TABLE encerramentos; Type: ACL; Schema: plataforma; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE plataforma.encerramentos TO notadual_plataforma;


--
-- Name: TABLE empresas; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.empresas TO notadual_app;


--
-- Name: COLUMN empresas.id; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(id) ON TABLE public.empresas TO notadual_plataforma;


--
-- Name: COLUMN empresas.tenant_id; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(tenant_id) ON TABLE public.empresas TO notadual_plataforma;


--
-- Name: COLUMN empresas.cnpj; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(cnpj) ON TABLE public.empresas TO notadual_plataforma;


--
-- Name: COLUMN empresas.razao_social; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(razao_social) ON TABLE public.empresas TO notadual_plataforma;


--
-- Name: COLUMN empresas.uf; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(uf) ON TABLE public.empresas TO notadual_plataforma;


--
-- Name: COLUMN empresas.criado_em; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(criado_em) ON TABLE public.empresas TO notadual_plataforma;


--
-- Name: TABLE tenant_membros; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.tenant_membros TO notadual_app;


--
-- Name: COLUMN tenant_membros.tenant_id; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(tenant_id) ON TABLE public.tenant_membros TO notadual_plataforma;


--
-- Name: COLUMN tenant_membros.papeis; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(papeis) ON TABLE public.tenant_membros TO notadual_plataforma;


--
-- Name: COLUMN tenant_membros.criado_em; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(criado_em) ON TABLE public.tenant_membros TO notadual_plataforma;


--
-- Name: TABLE tenants; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.tenants TO notadual_app;
GRANT SELECT,DELETE ON TABLE public.tenants TO notadual_plataforma;


--
-- Name: COLUMN tenants.id; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(id) ON TABLE public.tenants TO notadual_app;


--
-- Name: COLUMN tenants.nome; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(nome),UPDATE(nome) ON TABLE public.tenants TO notadual_app;


--
-- Name: COLUMN tenants.situacao; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(situacao) ON TABLE public.tenants TO notadual_plataforma;


--
-- Name: COLUMN tenants.situacao_motivo; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(situacao_motivo) ON TABLE public.tenants TO notadual_plataforma;


--
-- Name: COLUMN tenants.exportacao_prazo_ate; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(exportacao_prazo_ate) ON TABLE public.tenants TO notadual_plataforma;


--
-- PostgreSQL database dump complete
--
