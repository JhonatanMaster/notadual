-- Guarda de RLS. Falha se alguma tabela ou funcao do projeto ficar aberta.
--
-- Escopo sao as tabelas comuns e particionadas dos schemas public e plataforma, menos as que pertencem
-- a uma extensao. No Supabase o public do projeto so recebe tabelas das nossas migrations, mas uma
-- extensao instalada em public poderia trazer tabelas proprias, que nao seguem as nossas regras.
-- Tabela de public com tenant_id precisa de policy para notadual_app. Tabela de plataforma precisa de
-- policy para notadual_plataforma e nao pode ter privilegio nenhum de notadual_app.
-- Views precisam de security_invoker, materialized views nao podem existir, e nenhuma das duas pode ter
-- privilegio para os papeis da Data API.
-- As funcoes conferidas sao as de public, app e plataforma, tambem sem as de extensao.
-- Funcao SECURITY DEFINER de app ou plataforma precisa de dono que ignore a RLS, superusuario ou com
-- BYPASSRLS. Elas existem para enxergar linhas que a RLS de quem chamou esconderia, e com outro dono a
-- consulta voltaria vazia e a checagem passaria calada.

do $$
declare
  r record;
  papel text;
  falhas text[] := '{}';
begin
  for r in
    select c.oid, n.nspname, c.relname, c.relrowsecurity, c.relforcerowsecurity
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'plataforma')
      and c.relkind in ('r', 'p')
      and not exists (
        select 1 from pg_catalog.pg_depend d
        where d.classid = 'pg_catalog.pg_class'::regclass
          and d.objid = c.oid
          and d.deptype = 'e'
      )
    order by n.nspname, c.relname
  loop
    if not r.relrowsecurity then
      falhas := falhas || format('%I.%I sem RLS ligada', r.nspname, r.relname);
    end if;
    if not r.relforcerowsecurity then
      falhas := falhas || format('%I.%I sem FORCE RLS', r.nspname, r.relname);
    end if;

    if r.nspname = 'public'
       and (r.relname = 'tenants' or exists (
          select 1 from pg_catalog.pg_attribute a
          where a.attrelid = r.oid and a.attname = 'tenant_id' and not a.attisdropped))
       and not exists (
          select 1 from pg_catalog.pg_policy p
          where p.polrelid = r.oid
            and (select oid from pg_catalog.pg_roles where rolname = 'notadual_app') = any (p.polroles))
    then
      falhas := falhas || format('public.%I sem policy para notadual_app', r.relname);
    end if;

    if r.nspname = 'plataforma' then
      if not exists (
          select 1 from pg_catalog.pg_policy p
          where p.polrelid = r.oid
            and (select oid from pg_catalog.pg_roles where rolname = 'notadual_plataforma')
                = any (p.polroles))
      then
        falhas := falhas || format('plataforma.%I sem policy para notadual_plataforma', r.relname);
      end if;
      -- has_any_column_privilege pega tambem o grant por coluna, que has_table_privilege nao ve
      if pg_catalog.has_any_column_privilege('notadual_app', r.oid, 'select, insert, update')
         or pg_catalog.has_table_privilege('notadual_app', r.oid, 'delete, truncate, references, trigger')
      then
        falhas := falhas || format('plataforma.%I com privilegio para notadual_app', r.relname);
      end if;
    end if;

    foreach papel in array array['anon', 'authenticated', 'service_role'] loop
      if pg_catalog.has_any_column_privilege(papel, r.oid, 'select, insert, update')
         or pg_catalog.has_table_privilege(papel, r.oid, 'delete, truncate, references, trigger')
      then
        falhas := falhas || format('%I.%I com privilegio para %s', r.nspname, r.relname, papel);
      end if;
    end loop;
  end loop;

  -- Views e materialized views dos mesmos schemas. Sem security_invoker a view roda com os privilegios
  -- do dono, que ignora a RLS, e devolveria as linhas de todos os tenants. Materialized view nao tem RLS
  -- nenhuma, entao a regra mais simples e segura e nao existir nenhuma em public ou plataforma. Se um
  -- dia uma for necessaria, a guarda muda junto, com a justificativa.
  for r in
    select c.oid, n.nspname, c.relname, c.relkind,
           coalesce((select o.option_value::boolean
                     from pg_catalog.pg_options_to_table(c.reloptions) o
                     where o.option_name = 'security_invoker'), false) as security_invoker
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'plataforma')
      and c.relkind in ('v', 'm')
      and not exists (
        select 1 from pg_catalog.pg_depend d
        where d.classid = 'pg_catalog.pg_class'::regclass
          and d.objid = c.oid
          and d.deptype = 'e'
      )
    order by n.nspname, c.relname
  loop
    if r.relkind = 'm' then
      falhas := falhas || format('%I.%I e materialized view, que nao tem RLS', r.nspname, r.relname);
    elsif not r.security_invoker then
      falhas := falhas || format('%I.%I e view sem security_invoker', r.nspname, r.relname);
    end if;

    foreach papel in array array['anon', 'authenticated', 'service_role'] loop
      if pg_catalog.has_any_column_privilege(papel, r.oid, 'select, insert, update')
         or pg_catalog.has_table_privilege(papel, r.oid, 'delete, truncate, references, trigger')
      then
        falhas := falhas || format('%I.%I com privilegio para %s', r.nspname, r.relname, papel);
      end if;
    end loop;

    if r.nspname = 'plataforma'
       and (pg_catalog.has_any_column_privilege('notadual_app', r.oid, 'select, insert, update')
            or pg_catalog.has_table_privilege('notadual_app', r.oid, 'delete, truncate, references, trigger'))
    then
      falhas := falhas || format('plataforma.%I com privilegio para notadual_app', r.relname);
    end if;
  end loop;

  -- Sem usage no schema ninguem alcanca as tabelas, nem as que forem criadas depois sem revoke
  foreach papel in array array['anon', 'authenticated', 'service_role', 'notadual_app'] loop
    if pg_catalog.has_schema_privilege(papel, 'plataforma', 'usage, create') then
      falhas := falhas || format('schema plataforma com privilegio para %s', papel);
    end if;
  end loop;

  for r in
    select p.oid, n.nspname, p.proname, o.rolname as dono, o.rolsuper, o.rolbypassrls
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
    join pg_catalog.pg_roles o on o.oid = p.proowner
    where n.nspname in ('public', 'app', 'plataforma')
      and p.prosecdef
      and not exists (
        select 1 from pg_catalog.pg_depend d
        where d.classid = 'pg_catalog.pg_proc'::regclass
          and d.objid = p.oid
          and d.deptype = 'e'
      )
  loop
    if pg_catalog.has_function_privilege('anon', r.oid, 'execute')
       or pg_catalog.has_function_privilege('authenticated', r.oid, 'execute') then
      falhas := falhas || format('%I.%I e SECURITY DEFINER e executavel por anon ou authenticated',
                                 r.nspname, r.proname);
    end if;
    if r.nspname in ('app', 'plataforma') and not (r.rolsuper or r.rolbypassrls) then
      falhas := falhas || format('%I.%I e SECURITY DEFINER com dono %I, que nao ignora a RLS',
                                 r.nspname, r.proname, r.dono);
    end if;
  end loop;

  if pg_catalog.cardinality(falhas) > 0 then
    raise exception 'Guarda de RLS falhou: %', pg_catalog.array_to_string(falhas, '; ');
  end if;

  raise notice 'Guarda de RLS OK';
end
$$;
