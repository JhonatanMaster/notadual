-- Prova de isolamento entre tenants e das travas do cliente. Roda como postgres num unico bloco, que e
-- uma transacao so. Se qualquer caso falhar a excecao desfaz tudo, e no caminho feliz a limpeza do fim
-- apaga os dados, entao nada de teste fica no banco em nenhum dos dois casos.
-- Os CNPJs sao ficticios e nao passam na conta do digito verificador de proposito.

do $$
declare
  tenant_a constant uuid := '00000000-0000-4000-8000-00000000000a';
  tenant_b constant uuid := '00000000-0000-4000-8000-00000000000b';
  tenant_c constant uuid := '00000000-0000-4000-8000-00000000000c';
  dono_a constant uuid := '00000000-0000-4000-8000-0000000000a1';
  dono_b constant uuid := '00000000-0000-4000-8000-0000000000b1';
  comum_a constant uuid := '00000000-0000-4000-8000-0000000000a2';
  comum_b constant uuid := '00000000-0000-4000-8000-0000000000b2';
  dono_c constant uuid := '00000000-0000-4000-8000-0000000000c1';
  atual uuid;
  outro uuid;
  dono uuid;
  comum uuid;
  linhas bigint;
  visiveis_atual bigint;
  visiveis_outros bigint;
  tabela text;
  papel text;
  papeis_invalidos text;
  caso text;
  uf_invalida text;
  trocou boolean;
  pelo_catalogo boolean := false;
begin
  insert into public.tenants (id, nome) values
    (tenant_a, 'Tenant de teste A'),
    (tenant_b, 'Tenant de teste B');
  insert into public.tenant_membros (tenant_id, user_id, papeis) values
    (tenant_a, dono_a, array['dono']),
    (tenant_b, dono_b, array['dono']),
    (tenant_a, comum_a, array['emissor', 'caixa']),
    (tenant_b, comum_b, array['gestor']);
  insert into public.empresas (tenant_id, cnpj, razao_social) values
    (tenant_a, 'TESTEA00000100', 'Empresa de teste A'),
    (tenant_b, 'TESTEB00000100', 'Empresa de teste B');

  -- SET LOCAL ROLE funciona dentro do bloco via execute e vale ate o fim da transacao.
  execute 'set local role notadual_app';

  for i in 1..2 loop
    atual := case i when 1 then tenant_a else tenant_b end;
    outro := case i when 1 then tenant_b else tenant_a end;
    dono := case i when 1 then dono_a else dono_b end;
    comum := case i when 1 then comum_a else comum_b end;
    perform pg_catalog.set_config('app.tenant_id', atual::text, true);
    perform pg_catalog.set_config('app.user_id', comum::text, true);

    -- Leitura devolve so o tenant do contexto
    select count(*) filter (where id = atual), count(*) filter (where id <> atual)
      into visiveis_atual, visiveis_outros from public.tenants;
    if visiveis_atual <> 1 or visiveis_outros <> 0 then
      raise exception 'Caso leitura tenants no contexto %: esperado 1 e 0, veio % e %',
        atual, visiveis_atual, visiveis_outros;
    end if;

    select count(*) filter (where tenant_id = atual), count(*) filter (where tenant_id <> atual)
      into visiveis_atual, visiveis_outros from public.tenant_membros;
    if visiveis_atual <> 2 or visiveis_outros <> 0 then
      raise exception 'Caso leitura tenant_membros no contexto %: esperado 2 e 0, veio % e %',
        atual, visiveis_atual, visiveis_outros;
    end if;

    select count(*) filter (where tenant_id = atual), count(*) filter (where tenant_id <> atual)
      into visiveis_atual, visiveis_outros from public.empresas;
    if visiveis_atual <> 1 or visiveis_outros <> 0 then
      raise exception 'Caso leitura empresas no contexto %: esperado 1 e 0, veio % e %',
        atual, visiveis_atual, visiveis_outros;
    end if;

    -- Update e delete em linhas do outro tenant nao alcancam nada
    update public.tenants set nome = 'invadido' where id = outro;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso update tenants do outro no contexto %: % linhas alteradas', atual, linhas;
    end if;

    update public.tenant_membros set papeis = array['emissor'] where tenant_id = outro;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso update tenant_membros do outro no contexto %: % linhas alteradas', atual, linhas;
    end if;

    update public.empresas set razao_social = 'invadida' where tenant_id = outro;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso update empresas do outro no contexto %: % linhas alteradas', atual, linhas;
    end if;

    delete from public.empresas where tenant_id = outro;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso delete empresas do outro no contexto %: % linhas apagadas', atual, linhas;
    end if;

    delete from public.tenant_membros where tenant_id = outro;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso delete tenant_membros do outro no contexto %: % linhas apagadas', atual, linhas;
    end if;

    -- Insert com o tenant do outro e barrado pelo with check
    begin
      insert into public.empresas (tenant_id, cnpj, razao_social)
        values (outro, 'TESTEX00000100', 'Empresa intrusa');
      raise exception 'Caso insert empresas do outro no contexto %: insert aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    begin
      insert into public.tenant_membros (tenant_id, user_id, papeis)
        values (outro, '00000000-0000-4000-8000-0000000000ff', array['emissor']);
      raise exception 'Caso insert tenant_membros do outro no contexto %: insert aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    begin
      insert into public.tenants (id, nome) values (gen_random_uuid(), 'Tenant intruso');
      raise exception 'Caso insert tenants alheio no contexto %: insert aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    -- Mover a propria linha para o outro tenant tambem e barrado
    begin
      update public.empresas set tenant_id = outro where tenant_id = atual;
      raise exception 'Caso mover empresa para o outro no contexto %: update aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    -- O cliente muda o nome da propria conta, mas nao a situacao nem apaga a conta
    update public.tenants set nome = 'Tenant renomeado' where id = atual;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso renomear o proprio tenant no contexto %: % linhas alteradas', atual, linhas;
    end if;

    begin
      update public.tenants set situacao = 'ativo' where id = atual;
      raise exception 'Caso alterar situacao do proprio tenant no contexto %: update aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    begin
      delete from public.tenants where id = atual;
      raise exception 'Caso apagar o proprio tenant no contexto %: delete aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    begin
      delete from public.tenants where id = outro;
      raise exception 'Caso apagar o tenant do outro no contexto %: delete aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    -- Membro comum nao altera, nao remove e nao assume a linha do dono
    begin
      update public.tenant_membros set papeis = array['gestor'] where tenant_id = atual and user_id = dono;
      raise exception 'Caso membro comum altera o dono no contexto %: update aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    begin
      delete from public.tenant_membros where tenant_id = atual and user_id = dono;
      raise exception 'Caso membro comum remove o dono no contexto %: delete aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    begin
      update public.tenant_membros set papeis = array['dono'] where tenant_id = atual and user_id = comum;
      raise exception 'Caso membro comum vira dono no contexto %: update aceito', atual;
    exception when insufficient_privilege then
      null;
    end;

    -- O dono passa pela trava, mas o segundo dono e recusado pelo indice unico
    perform pg_catalog.set_config('app.user_id', dono::text, true);

    begin
      insert into public.tenant_membros (tenant_id, user_id, papeis)
        values (atual, '00000000-0000-4000-8000-0000000000fe', array['dono']);
      raise exception 'Caso segundo dono no contexto %: insert aceito', atual;
    exception when unique_violation then
      null;
    end;

    begin
      update public.tenant_membros set papeis = array['dono'] where tenant_id = atual and user_id = comum;
      raise exception 'Caso promover segundo dono no contexto %: update aceito', atual;
    exception when unique_violation then
      null;
    end;

    -- Papeis vazios, desconhecidos, demais ou dono combinado com outro papel sao recusados
    foreach papeis_invalidos in array array[
      '{}',
      '{admin}',
      '{caixa_nfce}',
      '{dono,gestor}',
      '{gestor,emissor,caixa,vendedor,comercial,recebimento,contador,gestor,emissor}'
    ] loop
      begin
        insert into public.tenant_membros (tenant_id, user_id, papeis)
          values (atual, '00000000-0000-4000-8000-0000000000fd', papeis_invalidos::text[]);
        raise exception 'Caso papeis invalidos % no contexto %: insert aceito', papeis_invalidos, atual;
      exception when check_violation then
        null;
      end;
    end loop;

    -- O dono altera os papeis de um membro comum
    update public.tenant_membros set papeis = array['emissor', 'contador']
      where tenant_id = atual and user_id = comum;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso dono altera membro comum no contexto %: % linhas alteradas', atual, linhas;
    end if;
  end loop;

  -- Transferencia da propriedade. A checagem de dono e adiada para o commit, mas o indice unico de
  -- dono nao, entao a ordem importa. O dono se rebaixa primeiro e promove o outro depois. O set
  -- constraints immediate dispara agora a checagem que so rodaria no commit.
  perform pg_catalog.set_config('app.tenant_id', tenant_a::text, true);
  perform pg_catalog.set_config('app.user_id', dono_a::text, true);
  update public.tenant_membros set papeis = array['gestor'] where tenant_id = tenant_a and user_id = dono_a;
  update public.tenant_membros set papeis = array['dono'] where tenant_id = tenant_a and user_id = comum_a;
  set constraints public.tenant_membros_exige_dono immediate;
  set constraints public.tenant_membros_exige_dono deferred;
  select count(*) into linhas
  from public.tenant_membros
  where tenant_id = tenant_a and user_id = comum_a and papeis = array['dono'];
  if linhas <> 1 then
    raise exception 'Caso transferir a propriedade: novo dono nao gravado';
  end if;

  -- O dono nao sai, nao se rebaixa e nao apaga todos os membros, inclusive a si, deixando a conta sem
  -- dono. O erro so aparece na checagem adiada, e o rollback do subbloco desfaz a mudanca e devolve a
  -- checagem para o commit
  perform pg_catalog.set_config('app.user_id', comum_a::text, true);
  foreach caso in array array['sair', 'rebaixar', 'apagar todos'] loop
    begin
      if caso = 'sair' then
        delete from public.tenant_membros where tenant_id = tenant_a and user_id = comum_a;
      elsif caso = 'apagar todos' then
        delete from public.tenant_membros where tenant_id = tenant_a;
      else
        update public.tenant_membros set papeis = array['gestor']
          where tenant_id = tenant_a and user_id = comum_a;
      end if;
      set constraints public.tenant_membros_exige_dono immediate;
      raise exception 'Caso dono % e deixa a conta sem dono: aceito', caso;
    exception when integrity_constraint_violation then
      if sqlerrm not like '%sem dono%' then
        raise;
      end if;
    end;
  end loop;

  -- Motivo do SECURITY DEFINER de app.conta_exige_dono. A checagem roda no commit, quando o
  -- app.tenant_id ja pode ser de outra conta. Com a RLS de quem disparou, a funcao nao acharia a conta A
  -- e a conta ficaria sem dono sem erro nenhum
  begin
    update public.tenant_membros set papeis = array['gestor']
      where tenant_id = tenant_a and user_id = comum_a;
    perform pg_catalog.set_config('app.tenant_id', tenant_b::text, true);
    set constraints public.tenant_membros_exige_dono immediate;
    raise exception 'Caso dono se rebaixa e o contexto muda para outra conta: aceito';
  exception when integrity_constraint_violation then
    if sqlerrm not like '%sem dono%' then
      raise;
    end if;
  end;

  -- Conta criada sem dono e recusada no commit. Criada com o dono na mesma transacao passa
  perform pg_catalog.set_config('app.tenant_id', tenant_c::text, true);
  perform pg_catalog.set_config('app.user_id', dono_c::text, true);
  begin
    insert into public.tenants (id, nome) values (tenant_c, 'Tenant de teste C');
    set constraints public.tenants_exige_dono immediate;
    raise exception 'Caso conta sem dono: aceita';
  exception when integrity_constraint_violation then
    if sqlerrm not like '%sem dono%' then
      raise;
    end if;
  end;

  insert into public.tenants (id, nome) values (tenant_c, 'Tenant de teste C');
  insert into public.tenant_membros (tenant_id, user_id, papeis) values (tenant_c, dono_c, array['dono']);
  set constraints public.tenants_exige_dono, public.tenant_membros_exige_dono immediate;
  set constraints public.tenants_exige_dono, public.tenant_membros_exige_dono deferred;
  perform pg_catalog.set_config('app.tenant_id', tenant_a::text, true);

  -- UF fora do formato da tabela do IBGE e recusada
  foreach uf_invalida in array array['sp', 'S1'] loop
    begin
      insert into public.empresas (tenant_id, cnpj, razao_social, uf)
        values (tenant_a, 'TESTEA00000200', 'Empresa com UF invalida', uf_invalida);
      raise exception 'Caso UF invalida %: insert aceito', uf_invalida;
    exception when check_violation then
      null;
    end;
  end loop;

  -- Contexto que nao e uuid falha fechado, com erro e nenhuma linha
  perform pg_catalog.set_config('app.tenant_id', 'nao-e-uuid', true);
  begin
    select count(*) into linhas from public.empresas;
    raise exception 'Caso contexto invalido: leitura aceita com % linhas', linhas;
  exception when invalid_text_representation then
    null;
  end;

  -- Sem contexto nenhuma linha aparece
  perform pg_catalog.set_config('app.tenant_id', '', true);
  select (select count(*) from public.tenants)
       + (select count(*) from public.tenant_membros)
       + (select count(*) from public.empresas)
    into linhas;
  if linhas <> 0 then
    raise exception 'Caso sem contexto: % linhas visiveis', linhas;
  end if;

  -- Papeis da Data API nao leem nada. A troca de papel fica dentro do bloco com exception porque o
  -- erro desfaz o subbloco e devolve o papel anterior.
  foreach papel in array array['authenticated', 'anon'] loop
    foreach tabela in array array['tenants', 'tenant_membros', 'empresas'] loop
      begin
        execute format('set local role %I', papel);
        execute format('select count(*) from public.%I', tabela);
        raise exception 'Caso Data API: % leu public.%', papel, tabela;
      exception when insufficient_privilege then
        null;
      end;
    end loop;
  end loop;

  execute 'reset role';

  -- O usuario de conexao sem SET ROLE nao le nada, por ser NOINHERIT. A variavel trocou sobrevive ao
  -- rollback do subbloco e separa o erro da leitura do erro da propria troca de papel.
  -- No Supabase o postgres pode nao ter SET no usuario de conexao, porque recebe so a admin option ao
  -- criar o papel. Nesse caso a troca falha e a prova passa a ser o privilegio efetivo no catalogo.
  foreach tabela in array array['tenants', 'tenant_membros', 'empresas'] loop
    trocou := false;
    begin
      execute 'set local role notadual_backend';
      trocou := true;
      execute format('select count(*) from public.%I', tabela);
      raise exception 'Caso notadual_backend sem SET ROLE: leu public.%', tabela;
    exception when insufficient_privilege then
      if not trocou then
        if pg_catalog.has_any_column_privilege('notadual_backend', format('public.%I', tabela)::regclass,
                                               'select, insert, update')
           or pg_catalog.has_table_privilege('notadual_backend', format('public.%I', tabela)::regclass,
                                             'delete, truncate') then
          raise exception 'Caso notadual_backend sem SET ROLE: privilegio efetivo em public.%', tabela;
        end if;
        pelo_catalogo := true;
      end if;
    end;
  end loop;

  delete from public.tenants where id in (tenant_a, tenant_b, tenant_c);

  if pelo_catalogo then
    raise notice 'Isolamento entre tenants OK, com notadual_backend conferido pelo catalogo';
  else
    raise notice 'Isolamento entre tenants OK';
  end if;
end
$$;
