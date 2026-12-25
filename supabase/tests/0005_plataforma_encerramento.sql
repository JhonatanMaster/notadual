-- Prova do console da plataforma e do encerramento de conta.
--
-- Limpeza. Auditoria e encerramentos nao podem ser apagados antes do prazo de retencao, nem pelo
-- postgres, entao o teste nao tenta apagar o que criou. Todos os casos rodam num subbloco que termina
-- com uma excecao proposital de codigo NDOK1. O subbloco desfaz tudo, inclusive as linhas de
-- auditoria e de encerramento, e o bloco de fora transforma esse codigo em aviso de sucesso. Qualquer
-- outro erro passa direto e falha a execucao. Assim o banco fica limpo nos dois casos, tambem no
-- Supabase, sem desligar trigger nenhum.
-- A sequencia do id da auditoria nao volta atras no rollback, o que so deixa um buraco na numeracao.
-- A corrente nao depende do id ser continuo.
-- NOTE: nao existe caso de purga que apaga encerramento vencido. As datas do encerramento sao gravadas
-- pelo banco no momento da gravacao, entao uma linha criada pelo teste nunca tem prazo vencido. O teste
-- prova o outro lado, que a purga recusa a linha recem criada mesmo com datas passadas enviadas pelo
-- console.
-- O teste roda numa transacao so, entao now fica parado no inicio dela e as datas gravadas pelo banco
-- com clock_timestamp ficam todas depois. Por isso o prazo de exportacao antecipado usa clock_timestamp.
-- Com now ele ficaria antes do cancelamento e seria recusado, como seria no console se a antecipacao
-- viesse na mesma transacao do cancelamento.
-- Os CNPJs sao ficticios e nao passam na conta do digito verificador de proposito.

do $$
declare
  tenant_a constant uuid := '00000000-0000-4000-8000-00000000000a';
  tenant_b constant uuid := '00000000-0000-4000-8000-00000000000b';
  tenant_c constant uuid := '00000000-0000-4000-8000-00000000000c';
  tenant_d constant uuid := '00000000-0000-4000-8000-00000000000d';
  tenant_e constant uuid := '00000000-0000-4000-8000-00000000000e';
  admin constant uuid := '00000000-0000-4000-8000-0000000000ad';
  linhas bigint;
  ids bigint[] := '{}';
  novo_id bigint;
  posicao_anterior bigint;
  ator uuid;
  ocorrido timestamptz;
  retido timestamptz;
  criado timestamptz;
  gerado timestamptz;
  abandonado timestamptz;
  exportacao_antiga timestamptz;
  exportacao timestamptz;
  prazo interval;
  r record;
begin
  begin
    insert into public.tenants (id, nome) values
      (tenant_a, 'Tenant de teste A'),
      (tenant_b, 'Tenant de teste B');
    insert into public.tenant_membros (tenant_id, user_id, papeis) values
      (tenant_a, '00000000-0000-4000-8000-0000000000a1', array['dono']),
      (tenant_b, '00000000-0000-4000-8000-0000000000b1', array['dono']),
      (tenant_b, '00000000-0000-4000-8000-0000000000b2', array['contador']);
    insert into public.empresas (tenant_id, cnpj, razao_social) values
      (tenant_a, 'TESTEA00000100', 'Empresa de teste A'),
      (tenant_b, 'TESTEB00000100', 'Empresa de teste B'),
      (tenant_b, 'TESTEB00000200', 'Filial de teste B');

    execute 'set local role notadual_plataforma';
    -- O admin nao e dono de nenhuma conta, entao a cascata precisa passar pela trava do dono sem ele
    perform pg_catalog.set_config('app.user_id', admin::text, true);

    -- Leitura de todas as contas, sem contexto de tenant
    select count(*) into linhas from public.tenants where id in (tenant_a, tenant_b);
    if linhas <> 2 then
      raise exception 'Caso leitura tenants: esperado 2, veio %', linhas;
    end if;
    select count(*) into linhas from public.tenant_membros where tenant_id in (tenant_a, tenant_b);
    if linhas <> 3 then
      raise exception 'Caso leitura tenant_membros: esperado 3, veio %', linhas;
    end if;
    select count(*) into linhas from public.empresas where tenant_id in (tenant_a, tenant_b);
    if linhas <> 3 then
      raise exception 'Caso leitura empresas: esperado 3, veio %', linhas;
    end if;

    -- Minimo da LGPD. Quem e o membro e a IE da empresa ficam fora do alcance do console
    begin
      perform m.user_id from public.tenant_membros m;
      raise exception 'Caso leitura user_id dos membros: leitura aceita';
    exception when insufficient_privilege then
      null;
    end;
    begin
      perform e.ie from public.empresas e;
      raise exception 'Caso leitura ie das empresas: leitura aceita';
    exception when insufficient_privilege then
      null;
    end;

    -- O console nao cria conta nem muda o nome
    begin
      insert into public.tenants (id, nome) values (gen_random_uuid(), 'Tenant do console');
      raise exception 'Caso console cria tenant: insert aceito';
    exception when insufficient_privilege then
      null;
    end;
    begin
      update public.tenants set nome = 'Renomeado pelo console' where id = tenant_a;
      raise exception 'Caso console renomeia tenant: update aceito';
    exception when insufficient_privilege then
      null;
    end;

    -- Conta ativa nao sai
    delete from public.tenants where id = tenant_a;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso apagar tenant ativo: % linhas apagadas', linhas;
    end if;

    -- Suspender ou cancelar exige motivo
    begin
      update public.tenants set situacao = 'suspenso' where id = tenant_a;
      raise exception 'Caso suspender sem motivo: update aceito';
    exception when check_violation then
      null;
    end;

    -- O console muda a situacao
    update public.tenants
      set situacao = 'suspenso', situacao_motivo = 'inadimplencia'
      where id = tenant_a;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso suspender tenant: % linhas alteradas', linhas;
    end if;

    -- Cancelar exige prazo para exportar
    begin
      update public.tenants set situacao = 'cancelado', situacao_motivo = 'pedido_cliente'
        where id = tenant_b;
      raise exception 'Caso cancelar sem prazo de exportacao: update aceito';
    exception when check_violation then
      null;
    end;

    -- O prazo e do cancelamento atual. Prazo no passado, ou no inicio da transacao, fica antes da data
    -- do cancelamento gravada pelo banco e e recusado
    foreach prazo in array array[interval '-1 day', interval '0'] loop
      begin
        update public.tenants
          set situacao = 'cancelado', situacao_motivo = 'pedido_cliente',
              exportacao_prazo_ate = now() + prazo
          where id = tenant_b;
        raise exception 'Caso cancelar com prazo de exportacao de % a partir de now: update aceito', prazo;
      exception when check_violation then
        null;
      end;
    end loop;

    update public.tenants
      set situacao = 'cancelado', situacao_motivo = 'pedido_cliente',
          exportacao_prazo_ate = now() + interval '30 days'
      where id = tenant_b;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso cancelar tenant: % linhas alteradas', linhas;
    end if;

    -- O prazo antecipado isola a regra do dossie nos casos seguintes. O prazo aberto tem caso proprio
    -- depois do dossie
    update public.tenants set exportacao_prazo_ate = pg_catalog.clock_timestamp() where id = tenant_b;

    -- Cancelada sem encerramento nao sai
    delete from public.tenants where id = tenant_b;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso apagar cancelado sem encerramento: % linhas apagadas', linhas;
    end if;

    -- Cancelada com encerramento ainda sem dossie tambem nao sai
    insert into plataforma.encerramentos
      (tenant_id, tenant_nome, cnpjs, motivo, solicitado_por, solicitado_em, cancelado_em)
      values (tenant_b, 'Tenant de teste B', array['TESTEB00000100', 'TESTEB00000200'],
              'pedido_cliente', admin, now(), now());

    delete from public.tenants where id = tenant_b;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso apagar cancelado sem dossie: % linhas apagadas', linhas;
    end if;

    -- Antes do dossie o encerramento aceita alteracao, menos a data de criacao, que e do banco. E nao
    -- sai sem prazo de retencao
    update plataforma.encerramentos set contrato_ref = 'CONTRATO-TESTE', criado_em = '2000-01-01'
      where tenant_id = tenant_b
      returning criado_em into criado;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso alterar encerramento antes do dossie: % linhas alteradas', linhas;
    end if;
    if criado < now() then
      raise exception 'Caso console escolhe criado_em do encerramento: % aceito', criado;
    end if;
    begin
      delete from plataforma.encerramentos where tenant_id = tenant_b;
      raise exception 'Caso apagar encerramento sem prazo de retencao: delete aceito';
    exception when restrict_violation then
      null;
    end;

    -- Dossie sem prazo ou com prazo menor que 5 anos recebe o minimo de 5 anos depois da data real do
    -- dossie, em vez de ser recusado. Cada caso roda num subbloco desfeito pelo codigo NDOK2, porque o
    -- dossie congela a linha
    foreach prazo in array array[null, interval '4 years'] loop
      begin
        update plataforma.encerramentos
          set dossie_sha256 = pg_catalog.repeat('a', 64), reter_ate = now() + prazo
          where tenant_id = tenant_b
          returning dossie_gerado_em, reter_ate into gerado, retido;
        if gerado < now() or retido is distinct from gerado + interval '5 years' then
          raise exception 'Caso dossie com prazo de %: dossie em % e prazo gravado %', prazo, gerado, retido;
        end if;
        raise exception 'Fim do caso do prazo do dossie' using errcode = 'NDOK2';
      exception when sqlstate 'NDOK2' then
        null;
      end;
    end loop;

    -- Dossie gerado. A data do dossie e do banco. A data futura enviada pelo console e ignorada, e o
    -- prazo maior que o minimo e mantido
    update plataforma.encerramentos
      set dossie_path = 'dossies/teste.pdf',
          dossie_sha256 = pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to('dossie', 'UTF8')), 'hex'),
          dossie_gerado_em = '2100-01-01',
          reter_ate = now() + interval '5 years 1 day'
      where tenant_id = tenant_b
      returning dossie_gerado_em, reter_ate into gerado, retido;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso gravar dossie: % linhas alteradas', linhas;
    end if;
    if gerado < now() or gerado > pg_catalog.clock_timestamp() then
      raise exception 'Caso console escolhe data futura do dossie: % aceita', gerado;
    end if;
    if retido <> now() + interval '5 years 1 day' then
      raise exception 'Caso dossie com prazo maior que o minimo: prazo informado nao foi mantido, veio %', retido;
    end if;

    -- Conta suspensa continua fora, mesmo com dossie de outra conta no banco
    delete from public.tenants where id = tenant_a;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso apagar tenant suspenso: % linhas apagadas', linhas;
    end if;

    -- Cancelada com dossie nao sai enquanto o prazo de exportacao estiver aberto
    update public.tenants set exportacao_prazo_ate = now() + interval '30 days' where id = tenant_b;
    delete from public.tenants where id = tenant_b;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso apagar cancelado com prazo de exportacao aberto: % linhas apagadas', linhas;
    end if;

    -- Com o prazo antecipado pelo console, a cancelada com dossie sai, levando membros e empresas em
    -- cascata. O set constraints dispara agora a checagem de dono adiada das linhas apagadas na cascata
    update public.tenants set exportacao_prazo_ate = pg_catalog.clock_timestamp() where id = tenant_b;
    delete from public.tenants where id = tenant_b;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso apagar cancelado com dossie: % linhas apagadas', linhas;
    end if;
    set constraints all immediate;
    set constraints all deferred;
    select (select count(*) from public.tenant_membros where tenant_id = tenant_b)
         + (select count(*) from public.empresas where tenant_id = tenant_b)
      into linhas;
    if linhas <> 0 then
      raise exception 'Caso cascata da exclusao: % linhas de membros e empresas restantes', linhas;
    end if;
    select count(*) into linhas from public.tenants where id = tenant_a;
    if linhas <> 1 then
      raise exception 'Caso exclusao afetou outra conta: tenant A sumiu';
    end if;

    -- Depois do dossie, so registrar a exclusao uma vez
    begin
      update plataforma.encerramentos set motivo = 'outro' where tenant_id = tenant_b;
      raise exception 'Caso alterar encerramento depois do dossie: update aceito';
    exception when restrict_violation then
      null;
    end;
    begin
      update plataforma.encerramentos set excluido_em = now(), motivo = 'outro'
        where tenant_id = tenant_b;
      raise exception 'Caso registrar exclusao junto com outra mudanca: update aceito';
    exception when restrict_violation then
      null;
    end;
    -- A protecao confere o valor enviado antes do trigger das datas, entao mudar a data do dossie e
    -- recusado em vez de ignorado
    begin
      update plataforma.encerramentos set excluido_em = now(), dossie_gerado_em = now() - interval '1 day'
        where tenant_id = tenant_b;
      raise exception 'Caso registrar exclusao mudando a data do dossie: update aceito';
    exception when restrict_violation then
      null;
    end;

    update plataforma.encerramentos set excluido_em = now() where tenant_id = tenant_b;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso registrar exclusao: % linhas alteradas', linhas;
    end if;

    begin
      update plataforma.encerramentos set excluido_em = now() + interval '1 day'
        where tenant_id = tenant_b;
      raise exception 'Caso registrar exclusao pela segunda vez: update aceito';
    exception when restrict_violation then
      null;
    end;
    begin
      delete from plataforma.encerramentos where tenant_id = tenant_b;
      raise exception 'Caso apagar encerramento dentro do prazo: delete aceito';
    exception when restrict_violation then
      null;
    end;

    -- Encerramento sobrevive a exclusao do tenant
    select count(*) into linhas from plataforma.encerramentos where tenant_id = tenant_b;
    if linhas <> 1 then
      raise exception 'Caso encerramento depois da exclusao: esperado 1, veio %', linhas;
    end if;

    -- Dossie de um cancelamento anterior a reativacao nao libera a exclusao do cancelamento seguinte.
    -- O prazo de exportacao antecipado isola a regra do dossie
    update public.tenants
      set situacao = 'cancelado', situacao_motivo = 'pedido_cliente',
          exportacao_prazo_ate = now() + interval '30 days'
      where id = tenant_a;
    update public.tenants set exportacao_prazo_ate = pg_catalog.clock_timestamp() where id = tenant_a
      returning exportacao_prazo_ate into exportacao_antiga;
    insert into plataforma.encerramentos (tenant_id, tenant_nome, motivo, solicitado_por, cancelado_em)
      values (tenant_a, 'Tenant de teste A', 'pedido_cliente', admin, now());
    update plataforma.encerramentos
      set dossie_sha256 = pg_catalog.repeat('b', 64), reter_ate = now() + interval '5 years 1 day'
      where tenant_id = tenant_a;

    -- A reativacao apaga o prazo de exportacao, que era do ciclo que terminou
    update public.tenants set situacao = 'ativo' where id = tenant_a
      returning exportacao_prazo_ate into exportacao;
    if exportacao is not null then
      raise exception 'Caso reativar conta cancelada: prazo de exportacao do ciclo anterior ficou %', exportacao;
    end if;

    -- O novo cancelamento nao reaproveita o prazo antigo, nem omitindo o prazo nem mandando de novo o
    -- valor do ciclo anterior
    begin
      update public.tenants set situacao = 'cancelado' where id = tenant_a;
      raise exception 'Caso novo cancelamento sem prazo depois da reativacao: update aceito';
    exception when check_violation then
      null;
    end;
    begin
      update public.tenants set situacao = 'cancelado', exportacao_prazo_ate = exportacao_antiga
        where id = tenant_a;
      raise exception 'Caso novo cancelamento com o prazo do ciclo anterior: update aceito';
    exception when check_violation then
      null;
    end;

    update public.tenants set situacao = 'cancelado', exportacao_prazo_ate = now() + interval '30 days'
      where id = tenant_a;
    update public.tenants set exportacao_prazo_ate = pg_catalog.clock_timestamp() where id = tenant_a;

    delete from public.tenants where id = tenant_a;
    get diagnostics linhas = row_count;
    if linhas <> 0 then
      raise exception 'Caso apagar com dossie anterior a reativacao: % linhas apagadas', linhas;
    end if;

    -- A data da situacao e do banco e o console nem tem update na coluna
    begin
      update public.tenants set situacao_desde = '2000-01-01' where id = tenant_a;
      raise exception 'Caso console escolhe situacao_desde: update aceito';
    exception when insufficient_privilege then
      null;
    end;

    -- O segundo cancelamento ganha encerramento proprio. Reativar antes do dossie abandona esse
    -- encerramento, com data e prazo de retencao gravados pelo banco
    insert into plataforma.encerramentos (tenant_id, tenant_nome, motivo, solicitado_por, cancelado_em)
      values (tenant_a, 'Tenant de teste A', 'inadimplencia', admin, now());
    update public.tenants set situacao = 'ativo' where id = tenant_a;
    select e.abandonado_em, e.reter_ate into abandonado, retido
    from plataforma.encerramentos e
    where e.tenant_id = tenant_a and e.dossie_sha256 is null;
    if abandonado is null then
      raise exception 'Caso reativar antes do dossie: encerramento aberto nao foi abandonado';
    end if;
    if retido is null or retido < abandonado + interval '5 years' then
      raise exception 'Caso prazo do encerramento abandonado: % menor que 5 anos depois do abandono', retido;
    end if;

    -- Abandonado congela, nao recebe dossie e nao sai dentro do prazo
    begin
      update plataforma.encerramentos set contrato_ref = 'CONTRATO-OUTRO'
        where tenant_id = tenant_a and abandonado_em is not null;
      raise exception 'Caso alterar encerramento abandonado: update aceito';
    exception when restrict_violation then
      null;
    end;
    begin
      update plataforma.encerramentos
        set dossie_sha256 = pg_catalog.repeat('f', 64), reter_ate = now() + interval '6 years'
        where tenant_id = tenant_a and abandonado_em is not null;
      raise exception 'Caso dossie em encerramento abandonado: update aceito';
    exception when restrict_violation then
      null;
    end;
    begin
      delete from plataforma.encerramentos where tenant_id = tenant_a and abandonado_em is not null;
      raise exception 'Caso apagar encerramento abandonado dentro do prazo: delete aceito';
    exception when restrict_violation then
      null;
    end;

    -- O terceiro cancelamento abre encerramento novo, porque o abandonado deixou de ser aberto. So um
    -- encerramento aberto por conta de cada vez
    update public.tenants set situacao = 'cancelado', exportacao_prazo_ate = now() + interval '30 days'
      where id = tenant_a;
    insert into plataforma.encerramentos (tenant_id, tenant_nome, motivo, solicitado_por, cancelado_em)
      values (tenant_a, 'Tenant de teste A', 'inadimplencia', admin, now());
    begin
      insert into plataforma.encerramentos (tenant_id, motivo) values (tenant_a, 'outro');
      raise exception 'Caso dois encerramentos abertos na mesma conta: insert aceito';
    exception when unique_violation then
      null;
    end;

    -- Dossie do ciclo atual libera a exclusao, e os encerramentos dos tres ciclos ficam
    update plataforma.encerramentos
      set dossie_sha256 = pg_catalog.repeat('e', 64), reter_ate = now() + interval '5 years 1 day'
      where tenant_id = tenant_a and dossie_sha256 is null and abandonado_em is null;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso dossie do terceiro ciclo: % linhas alteradas', linhas;
    end if;
    update public.tenants set exportacao_prazo_ate = pg_catalog.clock_timestamp() where id = tenant_a;
    delete from public.tenants where id = tenant_a;
    get diagnostics linhas = row_count;
    if linhas <> 1 then
      raise exception 'Caso apagar com dossie do ciclo atual: % linhas apagadas', linhas;
    end if;
    select count(*) into linhas from plataforma.encerramentos where tenant_id = tenant_a;
    if linhas <> 3 then
      raise exception 'Caso encerramentos dos tres ciclos depois da exclusao: esperado 3, veio %', linhas;
    end if;

    -- Encerramento aberto nao sai, nem com prazo de retencao definido. O prazo maior que o minimo e
    -- mantido
    insert into plataforma.encerramentos (tenant_id, motivo, reter_ate)
      values (tenant_c, 'outro', now() + interval '6 years')
      returning reter_ate into retido;
    if retido <> now() + interval '6 years' then
      raise exception 'Caso encerramento aberto com prazo maior que o minimo: prazo informado nao foi mantido, veio %',
        retido;
    end if;
    begin
      delete from plataforma.encerramentos where tenant_id = tenant_c;
      raise exception 'Caso apagar encerramento aberto: delete aceito';
    exception when restrict_violation then
      null;
    end;

    -- Encerramento aberto nao registra exclusao, porque a conta so sai com dossie
    begin
      update plataforma.encerramentos set excluido_em = now() where tenant_id = tenant_c;
      raise exception 'Caso registrar exclusao em encerramento aberto: update aceito';
    exception when check_violation then
      null;
    end;
    begin
      insert into plataforma.encerramentos (tenant_id, motivo, excluido_em)
        values (tenant_e, 'outro', now());
      raise exception 'Caso inserir encerramento com exclusao e sem dossie: insert aceito';
    exception when check_violation then
      null;
    end;

    -- Encerramento aberto com prazo menor que 5 anos recebe o minimo contado da criacao, em vez de ser
    -- recusado
    insert into plataforma.encerramentos (tenant_id, motivo, reter_ate)
      values (tenant_e, 'outro', now() + interval '1 year')
      returning criado_em, reter_ate into criado, retido;
    if retido is distinct from criado + interval '5 years' then
      raise exception 'Caso encerramento aberto com prazo de 1 ano: criado em % e prazo gravado %', criado, retido;
    end if;

    -- O console tambem marca o abandono, uma vez so. A data enviada e ignorada e o prazo fica em pelo
    -- menos 5 anos depois do abandono
    update plataforma.encerramentos set abandonado_em = '2000-01-01' where tenant_id = tenant_c
      returning abandonado_em, reter_ate into abandonado, retido;
    if abandonado < now() then
      raise exception 'Caso console escolhe a data do abandono: % aceita', abandonado;
    end if;
    if retido < abandonado + interval '5 years' then
      raise exception 'Caso prazo do abandono pelo console: % menor que 5 anos', retido;
    end if;
    begin
      update plataforma.encerramentos set abandonado_em = now() + interval '1 day'
        where tenant_id = tenant_c;
      raise exception 'Caso marcar o abandono pela segunda vez: update aceito';
    exception when restrict_violation then
      null;
    end;

    -- Datas passadas enviadas pelo console sao ignoradas. A linha nasce com as datas do banco, o prazo
    -- vencido vira o minimo de 5 anos depois do dossie e a purga recusa
    insert into plataforma.encerramentos
      (tenant_id, motivo, dossie_sha256, dossie_gerado_em, reter_ate, criado_em)
      values (tenant_d, 'outro', pg_catalog.repeat('c', 64),
              now() - interval '6 years', now() - interval '1 day', now() - interval '6 years')
      returning criado_em, dossie_gerado_em, reter_ate into criado, gerado, retido;
    if criado < now() or gerado < criado then
      raise exception 'Caso datas passadas no insert do encerramento: criado % e dossie % aceitos',
        criado, gerado;
    end if;
    if retido is distinct from gerado + interval '5 years' then
      raise exception 'Caso prazo vencido no insert do encerramento: dossie em % e prazo gravado %',
        gerado, retido;
    end if;
    begin
      delete from plataforma.encerramentos where tenant_id = tenant_d;
      raise exception 'Caso purga de encerramento recem criado: delete aceito';
    exception when restrict_violation then
      null;
    end;

    -- Auditoria das acoes. Data, prazo, posicao e hashes sao preenchidos pelo banco
    insert into plataforma.auditoria (ator_user_id, ator_tipo, acao, tenant_id, motivo, ip)
      values (admin, 'admin', 'conta_suspensa', tenant_a, 'inadimplencia', '192.0.2.10')
      returning id into novo_id;
    ids := ids || novo_id;
    insert into plataforma.auditoria (ator_user_id, ator_tipo, acao, tenant_id, motivo)
      values (admin, 'admin', 'conta_cancelada', tenant_b, 'pedido_cliente')
      returning id into novo_id;
    ids := ids || novo_id;
    insert into plataforma.auditoria (ator_tipo, acao, tenant_id, alvo)
      values ('sistema', 'dossie_gerado', tenant_b, '{"dossie": "dossies/teste.pdf"}')
      returning id into novo_id;
    ids := ids || novo_id;
    insert into plataforma.auditoria (ator_user_id, ator_tipo, acao, tenant_id, reter_ate)
      values (admin, 'admin', 'conta_excluida', tenant_b, now() + interval '6 years')
      returning id, reter_ate into novo_id, retido;
    ids := ids || novo_id;
    if retido <> now() + interval '6 years' then
      raise exception 'Caso retencao maior que o minimo: prazo informado nao foi mantido';
    end if;

    -- Acao de admin sem ator recebe o usuario do contexto
    insert into plataforma.auditoria (ator_tipo, acao, tenant_id)
      values ('admin', 'aviso_enviado', tenant_a)
      returning id, ator_user_id into novo_id, ator;
    ids := ids || novo_id;
    if ator is distinct from admin then
      raise exception 'Caso ator da acao de admin: esperado %, veio %', admin, ator;
    end if;

    -- Antecipacao do prazo de exportacao e abandono do encerramento sao acoes aceitas
    insert into plataforma.auditoria (ator_tipo, acao, tenant_id, motivo)
      values ('admin', 'exportacao_prazo_antecipado', tenant_b, 'pedido_cliente')
      returning id into novo_id;
    ids := ids || novo_id;
    insert into plataforma.auditoria (ator_tipo, acao, tenant_id)
      values ('sistema', 'encerramento_abandonado', tenant_a)
      returning id into novo_id;
    ids := ids || novo_id;

    -- Acao de admin sem autor e sem contexto e recusada
    perform pg_catalog.set_config('app.user_id', '', true);
    begin
      insert into plataforma.auditoria (ator_tipo, acao, tenant_id)
        values ('admin', 'aviso_enviado', tenant_a);
      raise exception 'Caso acao de admin sem autor: insert aceito';
    exception when check_violation then
      null;
    end;
    perform pg_catalog.set_config('app.user_id', admin::text, true);

    -- Prazo informado igual ou menor que o minimo vira o minimo de 5 anos, em vez de ser recusado
    foreach prazo in array array[interval '5 years', interval '1 year'] loop
      insert into plataforma.auditoria (ator_tipo, acao, reter_ate)
        values ('sistema', 'aviso_enviado', now() + prazo)
        returning id, ocorrido_em, reter_ate into novo_id, ocorrido, retido;
      ids := ids || novo_id;
      if retido <> ocorrido + interval '5 years' then
        raise exception 'Caso retencao de % informada: prazo gravado %', prazo, retido;
      end if;
    end loop;

    -- Cada linha confere com o proprio hash, ocupa a posicao seguinte a da linha anterior e aponta
    -- para o hash dela. A primeira aponta para a ultima linha que ja existia antes do teste, se houver.
    posicao_anterior := null;
    for r in
      select a.*,
             plataforma.auditoria_calcular_hash(a) as recalculado,
             (select x.hash from plataforma.auditoria x where x.posicao = a.posicao - 1) as hash_previo
      from plataforma.auditoria a
      where a.id = any (ids)
      order by pg_catalog.array_position(ids, a.id)
    loop
      if r.hash <> r.recalculado then
        raise exception 'Caso hash da auditoria: linha % nao confere', r.id;
      end if;
      if posicao_anterior is not null and r.posicao <> posicao_anterior + 1 then
        raise exception 'Caso posicao da auditoria: linha % fora da ordem de insercao', r.id;
      end if;
      if r.hash_anterior is distinct from r.hash_previo then
        raise exception 'Caso corrente da auditoria: linha % nao aponta para a anterior', r.id;
      end if;
      if r.reter_ate < r.ocorrido_em + interval '5 years' then
        raise exception 'Caso retencao da auditoria: linha % com prazo menor que 5 anos', r.id;
      end if;
      posicao_anterior := r.posicao;
    end loop;

    -- Quem insere nao escolhe hash, posicao nem data
    begin
      insert into plataforma.auditoria (ator_tipo, acao, hash)
        values ('admin', 'aviso_enviado', pg_catalog.repeat('0', 64));
      raise exception 'Caso inserir auditoria com hash escolhido: insert aceito';
    exception when insufficient_privilege then
      null;
    end;
    begin
      insert into plataforma.auditoria (ator_tipo, acao, posicao)
        values ('admin', 'aviso_enviado', 1);
      raise exception 'Caso inserir auditoria com posicao escolhida: insert aceito';
    exception when insufficient_privilege then
      null;
    end;

    -- Auditoria nao muda e nao sai antes do prazo
    begin
      update plataforma.auditoria set motivo = 'adulterado' where id = ids[1];
      raise exception 'Caso alterar auditoria pelo console: update aceito';
    exception when insufficient_privilege then
      null;
    end;
    begin
      delete from plataforma.auditoria where id = ids[1];
      raise exception 'Caso apagar auditoria dentro do prazo: delete aceito';
    exception when restrict_violation then
      null;
    end;

    -- Com os triggers ligados, nem o dono da tabela altera a auditoria ou o encerramento congelado
    execute 'reset role';
    begin
      update plataforma.auditoria set motivo = 'adulterado' where id = ids[1];
      raise exception 'Caso alterar auditoria como dono da tabela: update aceito';
    exception when restrict_violation then
      null;
    end;
    begin
      update plataforma.encerramentos set dossie_sha256 = pg_catalog.repeat('0', 64)
        where tenant_id = tenant_b;
      raise exception 'Caso alterar dossie como dono da tabela: update aceito';
    exception when restrict_violation then
      null;
    end;

    -- Truncate passaria por cima dos triggers de linha, por isso tem trigger proprio
    begin
      truncate plataforma.auditoria;
      raise exception 'Caso truncate da auditoria como dono da tabela: truncate aceito';
    exception when restrict_violation then
      null;
    end;
    begin
      truncate plataforma.encerramentos;
      raise exception 'Caso truncate dos encerramentos como dono da tabela: truncate aceito';
    exception when restrict_violation then
      null;
    end;

    -- O cliente nao enxerga o schema plataforma
    execute 'set local role notadual_app';
    begin
      perform 1 from plataforma.encerramentos;
      raise exception 'Caso notadual_app le encerramentos: leitura aceita';
    exception when insufficient_privilege then
      null;
    end;

    raise exception 'Fim do teste de encerramento' using errcode = 'NDOK1';
  exception
    when sqlstate 'NDOK1' then
      raise notice 'Encerramento da plataforma OK';
  end;
end
$$;
