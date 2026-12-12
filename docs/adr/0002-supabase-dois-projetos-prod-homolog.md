# ADR 0002. Supabase com dois projetos, produção e homologação

- **Situação:** aceita
- **Data:** 11/12/2026
- **Fase:** 0

## Contexto

O produto tem um modo homologação que envia notas à SEFAZ de testes. Uma nota de homologação nunca pode
se misturar com uma de produção, nem por bug. O banco precisa de isolamento entre empresas, login com
Google e armazenamento privado de XML e PDF, com custo inicial próximo de zero.

## Opções consideradas

1. **Um banco só, com coluna `tp_amb`.** Mais simples de operar, mas um filtro esquecido mistura
   ambientes, e testes de carga em homologação disputam recursos com a produção.
2. **Postgres próprio na VPS.** Controle total, mas backup, atualização, RLS com autenticação e
   Storage ficam todos por nossa conta.
3. **Supabase com dois projetos, um de produção e um de homologação.** Postgres gerenciado com RLS,
   Auth com Google e Storage privado. Separação física dos ambientes.

## Decisão

Opção 3. O backend tem dois datasources. O ambiente e o `tpAmb` são decididos no servidor, e o banco de
homologação tem `CHECK (tp_amb = 2)` nos documentos. O login com Google fica só no projeto de produção,
e o backend valida o JWT e escolhe o banco.

## Consequências

- Separação física: um bug não grava nota de produção no banco de homologação.
- Migrations aplicadas primeiro na homologação, duas vezes seguidas, e só depois na produção.
- O plano grátis pausa o projeto após uma semana sem uso, limita o banco a 500 MB e não tem PITR. Com
  cliente real, a produção migra para o plano pago.
- A RLS separa dois papéis. Para o papel `authenticated` do Supabase, as policies usam só `auth.uid()`
  com a associação em `tenant_membros`. O contexto `SET LOCAL app.tenant_id` vale apenas para o papel do
  backend, porque um cliente conectado direto ao banco pode definir qualquer variável de sessão. Nenhuma
  função `SECURITY DEFINER` nem `set_config` fica exposta a `anon` ou `authenticated`.
- Dois projetos significam duas configurações a manter. O `schema.sql` versionado e a conferência no CI
  reduzem o risco de divergência.
