-- Prova de que app.conta_exige_dono recusa rodar quando o dono da funcao nao ignora a RLS.
--
-- A funcao e SECURITY DEFINER e so enxerga a conta inteira no commit se o dono ignorar a RLS. A 0006
-- fez ela falhar fechado em vez de passar calada, e este teste troca o dono por um papel temporario sem
-- BYPASSRLS para ver a recusa.
-- Fica num arquivo proprio porque precisa criar papel, conceder o papel ao usuario que roda o teste e
-- trocar o dono da funcao. No script e no CI o postgres e superusuario e faz tudo isso. No Supabase o
-- postgres nao e superusuario, e essas permissoes nao foram conferidas la, entao o arquivo roda so no
-- script e no CI.
-- Limpeza. Tudo roda num subbloco que termina com a excecao proposital de codigo NDOK1. O rollback do
-- subbloco desfaz o papel temporario, o grant, a troca de dono e os dados de teste, e o fim do arquivo
-- confere que nada sobrou.
-- NOTE: migrations e testes tem numeracao propria. Este teste 0007 nao tem relacao com a migration
-- supabase/migrations/0007_correcoes_terceira_revisao_fase3.sql.

do $$
declare
  tenant_a constant uuid := '00000000-0000-4000-8000-00000000000a';
  dono_a constant uuid := '00000000-0000-4000-8000-0000000000a1';
  papel_temporario constant text := 'teste_dono_sem_bypassrls';
  dono_funcao text;
begin
  begin
    insert into public.tenants (id, nome) values (tenant_a, 'Tenant de teste A');
    insert into public.tenant_membros (tenant_id, user_id, papeis) values (tenant_a, dono_a, array['dono']);
    -- A checagem da criacao roda agora, ainda com o dono certo, para nao se misturar com o caso
    set constraints public.tenants_exige_dono, public.tenant_membros_exige_dono immediate;
    set constraints public.tenants_exige_dono, public.tenant_membros_exige_dono deferred;

    -- Trocar o dono exige poder entrar no papel novo e o papel novo ter create no schema da funcao,
    -- quando quem troca nao e superusuario
    execute format('create role %I nologin noinherit nobypassrls', papel_temporario);
    execute format('grant %I to current_user', papel_temporario);
    execute format('grant create on schema app to %I', papel_temporario);
    execute format('alter function app.conta_exige_dono() owner to %I', papel_temporario);

    begin
      insert into public.tenant_membros (tenant_id, user_id, papeis)
        values (tenant_a, '00000000-0000-4000-8000-0000000000a2', array['gestor']);
      set constraints public.tenant_membros_exige_dono immediate;
      raise exception 'Caso dono da funcao sem BYPASSRLS: mudanca de membro aceita';
    exception when object_not_in_prerequisite_state then
      if sqlerrm not like '%ignore a RLS%' then
        raise;
      end if;
    end;

    raise exception 'Fim do teste do dono sem BYPASSRLS' using errcode = 'NDOK1';
  exception
    when sqlstate 'NDOK1' then
      null;
  end;

  if exists (select 1 from pg_catalog.pg_roles where rolname = papel_temporario) then
    raise exception 'Limpeza do teste: o papel % sobrou', papel_temporario;
  end if;
  select o.rolname into dono_funcao
  from pg_catalog.pg_proc p
  join pg_catalog.pg_roles o on o.oid = p.proowner
  where p.oid = 'app.conta_exige_dono()'::regprocedure;
  if dono_funcao <> 'postgres' then
    raise exception 'Limpeza do teste: app.conta_exige_dono ficou com o dono %', dono_funcao;
  end if;
  if exists (select 1 from public.tenants where id = tenant_a) then
    raise exception 'Limpeza do teste: o tenant de teste sobrou';
  end if;

  raise notice 'Dono sem BYPASSRLS recusado OK';
end
$$;
