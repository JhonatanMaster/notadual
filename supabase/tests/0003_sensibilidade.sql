-- Prova de sensibilidade do teste de isolamento. Mostra que uma policy permissiva esquecida e detectada.
--
-- Este arquivo SEMPRE termina com erro, de proposito, para desfazer a policy e os dados criados.
-- Como interpretar o resultado.
--   Erro com SENSIBILIDADE OK significa que a leitura cruzada aconteceu com a policy permissiva e foi
--   detectada pela mesma contagem usada no 0002. E o resultado esperado.
--   Erro com SENSIBILIDADE FALHOU significa que nem a policy permissiva abriu a leitura cruzada, entao a
--   contagem do 0002 pode estar cega e precisa ser revista.
--   Qualquer outro erro indica problema de preparo, como migrations nao aplicadas.
-- Roda no script de schema e no CI, que guardam a saida e exigem o erro com SENSIBILIDADE OK. Qualquer
-- outro erro, ou nenhum erro, falha a execucao.

do $$
declare
  tenant_a constant uuid := '00000000-0000-4000-8000-00000000000a';
  tenant_b constant uuid := '00000000-0000-4000-8000-00000000000b';
  visiveis_outros bigint;
begin
  insert into public.tenants (id, nome) values
    (tenant_a, 'Tenant de teste A'),
    (tenant_b, 'Tenant de teste B');
  insert into public.empresas (tenant_id, cnpj, razao_social) values
    (tenant_a, 'TESTEA00000100', 'Empresa de teste A'),
    (tenant_b, 'TESTEB00000100', 'Empresa de teste B');

  -- Policies permissivas se somam com OR, entao esta abre a leitura de todas as empresas
  create policy sensibilidade_vazamento on public.empresas
    as permissive for select to notadual_app using (true);

  execute 'set local role notadual_app';
  perform pg_catalog.set_config('app.tenant_id', tenant_a::text, true);

  select count(*) filter (where tenant_id <> tenant_a) into visiveis_outros from public.empresas;

  if visiveis_outros > 0 then
    raise exception 'SENSIBILIDADE OK, leitura cruzada detectada com % linha(s) de outro tenant. Tudo desfeito',
      visiveis_outros;
  end if;

  raise exception 'SENSIBILIDADE FALHOU, a policy permissiva nao abriu a leitura cruzada';
end
$$;
