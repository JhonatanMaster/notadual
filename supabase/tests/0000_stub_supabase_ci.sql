-- Papeis da Data API do Supabase para o Postgres puro usado no CI e no script de schema.
-- No Supabase eles ja existem e este arquivo nao faz nada, por isso nunca entra nas migrations.
-- service_role recebe BYPASSRLS como no Supabase, para o teste provar que quem fecha a porta sao os
-- revokes, e nao a RLS.

do $$
begin
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'anon') then
    create role anon nologin noinherit;
  end if;
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'authenticated') then
    create role authenticated nologin noinherit;
  end if;
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'service_role') then
    create role service_role nologin noinherit bypassrls;
  end if;
end
$$;
