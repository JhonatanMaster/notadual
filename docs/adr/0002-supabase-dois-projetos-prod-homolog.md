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

## Adendo da fase 3 (25/12/2026)

Detalhes de como a RLS foi implementada nas primeiras migrations.

- **Papéis de trabalho.** `notadual_app`, do backend dos clientes, e `notadual_plataforma`, do console
  do dono do SaaS. Os dois são `NOLOGIN`, `NOBYPASSRLS`, `NOINHERIT`, `NOCREATEROLE`, `NOCREATEDB` e
  `NOSUPERUSER`. Como nenhum ignora a RLS, um bug na API não basta para ler dados de outro tenant.
- **Usuários de conexão próprios.** `notadual_backend`, membro só de `notadual_app`, e
  `notadual_backend_plataforma`, membro só de `notadual_plataforma`, um por datasource. O backend deixa
  de usar o `postgres`. São `NOINHERIT` e criados sem senha. A senha é definida direto no banco, fora do
  Git, e fica só no Dokploy. Sem privilégio próprio, o usuário precisa trocar de papel com
  `set local role` em cada transação, e se esquecer recebe erro de permissão. Falta confirmar que o
  pooler do Supabase aceita esses usuários.
- **Contexto da transação.** `set_config('app.tenant_id', '<uuid>', true)` e
  `set_config('app.user_id', '<uuid>', true)`, válidos só para a transação, lidos por
  `app.tenant_atual()` e `app.usuario_atual()`. As funções não são `SECURITY DEFINER`, têm `search_path`
  vazio e só os papéis de trabalho podem executá-las. Sem contexto elas devolvem nulo e nenhuma linha
  aparece.
- **Policies.** As de `notadual_app` são por tenant, com `using` e `with check` comparando o
  `tenant_id` com o contexto. As de `notadual_plataforma` leem todas as contas, mas os grants por coluna
  limitam o que o console vê e altera: só as colunas mínimas de membros e empresas, só as colunas de
  situação de `tenants` e nenhum insert em `public`. RLS ligada e forçada em toda tabela de `public` e
  de `plataforma`.
- **Situação da conta só pelo console.** `notadual_app` só cria a conta e muda o nome, sem delete.
- **Sempre exatamente um dono por conta.** O índice único parcial recusa o segundo dono, e constraint
  triggers adiados para o commit recusam conta sem dono, inclusive a criada sem dono e a que perde o
  dono por saída, rebaixamento ou remoção de todos os membros. A função da checagem é `SECURITY
  DEFINER`, com dono que ignora a RLS, para enxergar a conta mesmo que o contexto mude antes do commit.
  Um trigger só deixa o próprio dono mexer na linha do dono, e a propriedade passa por transferência
  na mesma transação, com o dono se rebaixando antes de promover o novo.
- **Schema `plataforma`** com `auditoria` (só inserção, hash sha256 encadeado, retenção mínima de 5
  anos, autor obrigatório na ação de admin) e `encerramentos`, um por ciclo de cancelamento, com no
  máximo um aberto por conta. O banco completa o prazo de guarda do dossiê, com no mínimo 5 anos
  depois da data real dele, e o encerramento congela depois do dossiê. Se a conta for reativada antes
  do dossiê, o banco marca o encerramento como abandonado, com retenção de 5 anos a partir do abandono,
  para o dado pessoal ter prazo. As datas de criação, do dossiê e do abandono são gravadas pelo banco.
  O schema fica fora da Data API e sem acesso de `notadual_app`, e as tabelas não têm chave estrangeira
  para `tenants`, para sobreviver à exclusão da conta.
- **Exclusão de conta só com dossiê do cancelamento atual e prazo de exportação vencido.** A policy de
  delete de `notadual_plataforma` em `tenants` só alcança conta cancelada com `exportacao_prazo_ate`
  vencido e com encerramento cujo dossiê foi gerado depois do início da situação atual, datas que o
  console não escolhe. O prazo de exportação é do cancelamento atual: precisa ser igual ou posterior ao
  início da situação, é apagado quando a conta sai de cancelada e é comparado com a hora real do
  delete (`clock_timestamp`), a mesma régua das datas gravadas pelo banco. Se o cliente pedir antes, o
  console antecipa o prazo numa mudança posterior ao cancelamento. A cascata leva membros e
  empresas, e auditoria e encerramento ficam.
- **Data API fechada.** `anon`, `authenticated` e `service_role` não têm privilégio em nenhuma tabela, e
  o privilégio padrão do Supabase em `public` foi revogado de `anon` e `authenticated`. O
  `service_role` também fica de fora porque ignora a RLS, e o backend não precisa dele.
- **Sem policies para `authenticated` por enquanto.** Quando o frontend precisar ler o banco direto,
  as policies desse papel vão usar só `auth.uid()` com `tenant_membros`, como decidido acima.
- **`tenant_membros.user_id` sem chave estrangeira para `auth.users`**, porque o login vive só no
  projeto de produção e o cadastro precisa existir igual na homologação.
- **Guardas automáticas.** Uma falha se alguma tabela ficar sem RLS forçada ou sem a policy do papel
  certo. Outra falha se algum papel do NotaDual ganhar poder de administração, privilégio repassável
  ou membro fora da lista fechada.
- **`schema.sql` gerado a partir das migrations** num Postgres descartável, no script local e no CI. A
  conferência contra o banco de homologação é feita na aplicação de cada migration.
