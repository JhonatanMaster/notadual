-- Empresas emitentes de cada tenant.

-- O CNPJ aceita letras nas 12 primeiras posicoes porque o CNPJ alfanumerico passa a ser emitido em
-- 2026. Os 2 digitos verificadores continuam numericos.
-- O unique de tenant_id com id existe para tabelas futuras referenciarem a empresa junto com o tenant,
-- o que impede apontar para empresa de outro tenant mesmo com bug na API.
-- O regime tributario e o CRT nao ficam aqui porque mudam com o tempo. Eles vao para o perfil fiscal
-- com vigencia, para uma nota antiga continuar com o regime da data em que foi emitida.
create table if not exists public.empresas (
  id uuid not null default gen_random_uuid(),
  tenant_id uuid not null,
  cnpj char(14) not null,
  razao_social text not null,
  ie text,
  uf char(2),
  cmun char(7),
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  constraint empresas_pkey primary key (id),
  constraint empresas_tenant_id_fkey foreign key (tenant_id)
    references public.tenants (id) on delete cascade,
  constraint empresas_cnpj_check check (cnpj ~ '^[0-9A-Z]{12}[0-9]{2}$'),
  constraint empresas_cmun_check check (cmun ~ '^[0-9]{7}$'),
  constraint empresas_tenant_id_cnpj_key unique (tenant_id, cnpj),
  constraint empresas_tenant_id_id_key unique (tenant_id, id)
);

comment on table public.empresas is
  'Empresas emitentes de NFe e NFCe de cada tenant.';

create or replace trigger empresas_atualizado_em
  before update on public.empresas
  for each row execute function app.tocar_atualizado_em();

alter table public.empresas enable row level security;
alter table public.empresas force row level security;

drop policy if exists empresas_tenant on public.empresas;
create policy empresas_tenant on public.empresas
  for all
  to notadual_app
  using (tenant_id = (select app.tenant_atual()))
  with check (tenant_id = (select app.tenant_atual()));

drop policy if exists empresas_plataforma_leitura on public.empresas;
create policy empresas_plataforma_leitura on public.empresas
  for select
  to notadual_plataforma
  using (true);

revoke all on table public.empresas
  from anon, authenticated, service_role, notadual_app, notadual_plataforma;

grant select, insert, update, delete on table public.empresas to notadual_app;

-- O console identifica a empresa no resumo e no dossie, sem IE nem endereco.
grant select (id, tenant_id, cnpj, razao_social, uf, criado_em)
  on table public.empresas to notadual_plataforma;
