-- Guarda de papeis. Falha se algum papel do NotaDual ganhar poder de administracao, se receber grant
-- com heranca, se a lista de membros diretos ou indiretos sair da lista fechada ou se o console da
-- plataforma ganhar escrita alem do previsto.
--
-- Os privilegios sao lidos direto das ACLs do catalogo, e nao do information_schema, porque as
-- visoes do information_schema so mostram grants ligados aos papeis do usuario que consulta.
--
-- Admin option. Num Postgres 16 ou mais novo em que o postgres nao e superusuario, como no Supabase,
-- quem cria um papel recebe admin option sobre ele automaticamente, e o postgres precisa dela para
-- definir a senha dos usuarios de conexao. Por isso a admin option do postgres sobre os papeis do
-- NotaDual e aceita. Qualquer outra admin option envolvendo esses papeis falha.

do $$
declare
  r record;
  falhas text[] := '{}';
  papeis_notadual constant text[] := array[
    'notadual_app', 'notadual_plataforma', 'notadual_backend', 'notadual_backend_plataforma'];
  -- situacao_desde fica de fora porque e gravada pelo banco
  colunas_situacao constant text[] := array[
    'situacao', 'situacao_motivo', 'exportacao_prazo_ate'];
begin
  -- Atributos de cada papel
  for r in
    select nome, p.rolname, p.rolsuper, p.rolbypassrls, p.rolcreaterole, p.rolcreatedb,
           p.rolreplication, p.rolinherit, p.rolcanlogin
    from pg_catalog.unnest(papeis_notadual) as nome
    left join pg_catalog.pg_roles p on p.rolname = nome
  loop
    if r.rolname is null then
      falhas := falhas || format('papel %s nao existe', r.nome);
      continue;
    end if;
    if r.rolsuper or r.rolbypassrls or r.rolcreaterole or r.rolcreatedb or r.rolreplication then
      falhas := falhas || format('papel %s com atributo de administracao', r.nome);
    end if;
    -- Com INHERIT o usuario de conexao herdaria tudo sem SET ROLE, e um papel concedido ao papel de
    -- trabalho ampliaria o acesso calado
    if r.rolinherit then
      falhas := falhas || format('papel %s com INHERIT', r.nome);
    end if;
    if r.nome in ('notadual_app', 'notadual_plataforma') and r.rolcanlogin then
      falhas := falhas || format('papel %s com LOGIN', r.nome);
    end if;
  end loop;

  -- Admin option
  for r in
    select g.rolname as papel, m.rolname as membro
    from pg_catalog.pg_auth_members am
    join pg_catalog.pg_roles g on g.oid = am.roleid
    join pg_catalog.pg_roles m on m.oid = am.member
    where am.admin_option
      and (m.rolname = any (papeis_notadual)
           or (g.rolname = any (papeis_notadual) and m.rolname <> 'postgres'))
  loop
    falhas := falhas || format('%s com admin option sobre %s', r.membro, r.papel);
  end loop;

  -- Lista fechada de membros dos papeis de trabalho
  for r in
    select g.rolname as papel, m.rolname as membro
    from pg_catalog.pg_auth_members am
    join pg_catalog.pg_roles g on g.oid = am.roleid
    join pg_catalog.pg_roles m on m.oid = am.member
    where (g.rolname = 'notadual_app' and m.rolname not in ('postgres', 'notadual_backend'))
       or (g.rolname = 'notadual_plataforma'
           and m.rolname not in ('postgres', 'notadual_backend_plataforma'))
  loop
    falhas := falhas || format('%s fora da lista de membros de %s', r.membro, r.papel);
  end loop;

  -- Desde o Postgres 16 a heranca tambem e uma opcao de cada grant, e nao so atributo do papel. Um grant
  -- com inherit faria o usuario de conexao herdar o papel de trabalho sem SET ROLE, mesmo com o papel
  -- NOINHERIT. Nenhum papel do NotaDual pode receber grant assim.
  -- O grant de notadual_app e notadual_plataforma ao postgres herda por padrao, e e aceito. O postgres
  -- ja e dono das tabelas e ignora a RLS, entao herdar os papeis de trabalho nao amplia nada.
  for r in
    select g.rolname as papel, m.rolname as membro
    from pg_catalog.pg_auth_members am
    join pg_catalog.pg_roles g on g.oid = am.roleid
    join pg_catalog.pg_roles m on m.oid = am.member
    where am.inherit_option
      and m.rolname = any (papeis_notadual)
  loop
    falhas := falhas || format('%s herda %s pelo grant', r.membro, r.papel);
  end loop;

  -- Lista fechada tambem para membros indiretos. A lista acima so ve grants diretos, e um papel
  -- intermediario abriria o caminho. pg_has_role com MEMBER segue a corrente inteira e conta qualquer
  -- forma de pertencimento, com heranca, com SET ou so com admin option, que permite conceder o papel
  -- a si mesmo.
  -- Superusuarios ficam de fora porque ja passam por cima de tudo. No Supabase isso cobre o
  -- supabase_admin. O postgres entra na lista porque e dono das tabelas e precisa trocar de papel nos
  -- testes, e no Supabase recebe admin option sobre os papeis que cria.
  -- NOTE: um papel do Supabase que seja membro do postgres aparece aqui como membro indireto. Se a
  -- homologacao mostrar algum, ele precisa ser avaliado e, se aceito, entrar na lista com a justificativa.
  for r in
    with alvos (alvo, permitidos) as (
      values
        ('notadual_app', array['notadual_app', 'notadual_backend', 'postgres']),
        ('notadual_plataforma', array['notadual_plataforma', 'notadual_backend_plataforma', 'postgres']),
        ('notadual_backend', array['notadual_backend', 'postgres']),
        ('notadual_backend_plataforma', array['notadual_backend_plataforma', 'postgres'])
    )
    select p.rolname as membro, a.alvo
    from alvos a
    cross join pg_catalog.pg_roles p
    where not p.rolsuper
      and p.rolname <> all (a.permitidos)
      and pg_catalog.pg_has_role(p.oid, a.alvo::name, 'MEMBER')
    order by a.alvo, p.rolname
  loop
    falhas := falhas || format('%s e membro direto ou indireto de %s fora da lista', r.membro, r.alvo);
  end loop;

  -- Cada usuario de conexao entra num papel so, e os papeis de trabalho nao entram em nenhum
  for r in
    select m.rolname as membro, g.rolname as papel
    from pg_catalog.pg_auth_members am
    join pg_catalog.pg_roles g on g.oid = am.roleid
    join pg_catalog.pg_roles m on m.oid = am.member
    where m.rolname in ('notadual_app', 'notadual_plataforma')
       or (m.rolname = 'notadual_backend' and g.rolname <> 'notadual_app')
       or (m.rolname = 'notadual_backend_plataforma' and g.rolname <> 'notadual_plataforma')
  loop
    falhas := falhas || format('%s e membro de %s', r.membro, r.papel);
  end loop;

  -- Privilegio repassavel e privilegio direto dos usuarios de conexao, em tabelas, sequencias,
  -- colunas, schemas e funcoes
  for r in
    with acls as (
      select format('%I.%I', n.nspname, c.relname) as objeto, (pg_catalog.aclexplode(c.relacl)).*
      from pg_catalog.pg_class c
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
      where c.relacl is not null
      union all
      select format('%I.%I.%I', n.nspname, c.relname, a.attname), (pg_catalog.aclexplode(a.attacl)).*
      from pg_catalog.pg_attribute a
      join pg_catalog.pg_class c on c.oid = a.attrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
      where a.attacl is not null
      union all
      select format('schema %I', n.nspname), (pg_catalog.aclexplode(n.nspacl)).*
      from pg_catalog.pg_namespace n
      where n.nspacl is not null
      union all
      select format('funcao %I.%I', n.nspname, p.proname), (pg_catalog.aclexplode(p.proacl)).*
      from pg_catalog.pg_proc p
      join pg_catalog.pg_namespace n on n.oid = p.pronamespace
      where p.proacl is not null
    )
    select acls.objeto, acls.privilege_type, acls.is_grantable, g.rolname
    from acls
    join pg_catalog.pg_roles g on g.oid = acls.grantee
    where g.rolname = any (papeis_notadual)
      and (acls.is_grantable
           or g.rolname in ('notadual_backend', 'notadual_backend_plataforma'))
  loop
    if r.is_grantable then
      falhas := falhas || format('%s com %s repassavel em %s', r.rolname, r.privilege_type, r.objeto);
    else
      falhas := falhas || format('%s com %s direto em %s', r.rolname, r.privilege_type, r.objeto);
    end if;
  end loop;

  -- O console nunca cria linha em public e so escreve nas colunas de situacao de tenants
  for r in
    select c.oid, c.relname
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
  loop
    if pg_catalog.has_any_column_privilege('notadual_plataforma', r.oid, 'insert') then
      falhas := falhas || format('notadual_plataforma com insert em public.%I', r.relname);
    end if;
    if r.relname <> 'tenants' then
      if pg_catalog.has_any_column_privilege('notadual_plataforma', r.oid, 'update') then
        falhas := falhas || format('notadual_plataforma com update em public.%I', r.relname);
      end if;
      if pg_catalog.has_table_privilege('notadual_plataforma', r.oid, 'delete') then
        falhas := falhas || format('notadual_plataforma com delete em public.%I', r.relname);
      end if;
    end if;
  end loop;

  for r in
    select a.attname
    from pg_catalog.pg_attribute a
    where a.attrelid = 'public.tenants'::regclass
      and a.attnum > 0
      and not a.attisdropped
  loop
    if pg_catalog.has_column_privilege('notadual_plataforma', 'public.tenants'::regclass,
                                       r.attname, 'update')
       <> (r.attname = any (colunas_situacao)) then
      falhas := falhas || format('update de notadual_plataforma em public.tenants.%I fora do previsto',
                                 r.attname);
    end if;
  end loop;

  if pg_catalog.cardinality(falhas) > 0 then
    raise exception 'Guarda de papeis falhou: %', pg_catalog.array_to_string(falhas, '; ');
  end if;

  raise notice 'Guarda de papeis OK';
end
$$;
