# Banco do NotaDual (Supabase Postgres)

Estrutura do banco dos dois projetos Supabase (produção e homologação), sempre por arquivo. Motivo e
decisões em [ADR 0002](../docs/adr/0002-supabase-dois-projetos-prod-homolog.md).

```
supabase/
  migrations/   NNNN_descricao.sql, aplicadas em ordem
  tests/        stub do CI, guardas de RLS e de papéis, isolamento, encerramento, auditoria em
                repeatable read, dono da checagem sem BYPASSRLS e prova de sensibilidade
  schema.sql    estrutura gerada a partir das migrations, nunca editada à mão
```

## Schemas

| Schema | Conteúdo | Quem acessa |
|---|---|---|
| `public` | Tabelas de negócio dos clientes (`tenants`, `tenant_membros`, `empresas`) | `notadual_app`, preso a um tenant. `notadual_plataforma` lê as colunas mínimas, muda só a situação da conta e exclui só conta cancelada com dossiê do cancelamento atual e prazo de exportação vencido |
| `app` | Funções internas (`tenant_atual`, `usuario_atual`, triggers) | Execução concedida função por função |
| `plataforma` | Auditoria e encerramentos do console da plataforma | Só `notadual_plataforma`. `notadual_app`, `anon`, `authenticated` e `service_role` não têm nem `usage` no schema |

`app` e `plataforma` ficam fora da lista de schemas da Data API do Supabase.

## Papéis e usuários de conexão

| Papel | Tipo | Para que serve |
|---|---|---|
| `notadual_app` | `NOLOGIN` | Papel de trabalho do backend dos clientes. Toda policy de `public` com `tenant_id` vale para ele |
| `notadual_plataforma` | `NOLOGIN` | Papel de trabalho do console da plataforma (admin do SaaS). Lê todos os tenants, muda só a situação da conta e só exclui conta cancelada com dossiê e vencido o prazo de exportação |
| `notadual_backend` | `LOGIN` | Usuário de conexão do datasource dos clientes. Membro só de `notadual_app` |
| `notadual_backend_plataforma` | `LOGIN` | Usuário de conexão do datasource da plataforma. Membro só de `notadual_plataforma` |

Todos são `NOBYPASSRLS`, `NOINHERIT`, `NOCREATEROLE`, `NOCREATEDB` e `NOSUPERUSER`. Desde o Postgres 16
a herança também é uma opção de cada grant, e os grants aos usuários de conexão são sem herança. O
`postgres` é membro dos dois papéis de trabalho só para os testes e o MCP conseguirem trocar de papel.

**Senha.** Os usuários de conexão são criados **sem senha** e não entram até a senha ser definida direto
no banco (`alter role ... password ...`), fora do Git. A senha fica só nas variáveis do Dokploy. Nunca
escrever a senha em migration, script ou issue. Conferir se o pooler do Supabase aceita esses usuários
antes de trocar o datasource.

**Troca de papel.** Por causa do `NOINHERIT`, o usuário de conexão sozinho não tem privilégio nenhum em
tabela. Se o backend esquecer de trocar de papel, recebe erro de permissão, e nunca acesso amplo.

## Migrations

| Arquivo | Conteúdo | Homologação |
|---|---|---|
| `0001_base_schema_app_e_papel_backend.sql` | Schemas `app` e `plataforma`, papéis de trabalho, usuários de conexão e funções de contexto | Aplicada em 25/12/2026 |
| `0002_identidade_tenants_e_membros.sql` | `tenants`, `tenant_membros`, trava da linha do dono e policies | Aplicada em 25/12/2026 |
| `0003_cadastro_empresas.sql` | `empresas` | Aplicada em 25/12/2026 |
| `0004_plataforma_auditoria_e_encerramento.sql` | `plataforma.auditoria`, `plataforma.encerramentos` e policy de exclusão de conta | Aplicada em 25/12/2026 |
| `0005_correcoes_revisao_fase3.sql` | Correções da revisão. Dono obrigatório em toda conta, motivo da situação, `situacao_desde` pelo banco, encerramento por ciclo com dossiê do cancelamento atual, prazo do encerramento, posição da corrente da auditoria e UF | Aplicada em 25/12/2026 |
| `0006_correcoes_segunda_revisao_fase3.sql` | Correções da segunda revisão. Checagem de dono que recusa rodar sem ignorar a RLS, datas do encerramento pelo banco, abandono do encerramento aberto na reativação, exclusão só com prazo de exportação vencido, autor obrigatório na ação de admin e `situacao_desde` sem update do console | Aplicada em 25/12/2026 |
| `0007_correcoes_terceira_revisao_fase3.sql` | Correções da terceira revisão. Prazo de exportação do cancelamento atual (apagado quando a conta sai de cancelada), exclusão comparando o prazo com `clock_timestamp`, prazo de guarda do encerramento completado pelo banco, exclusão registrada só em encerramento com dossiê e as ações `exportacao_prazo_antecipado` e `encerramento_abandonado` na auditoria | Aplicada em 25/12/2026 |

Migrations e testes têm numeração própria. A migration `0006_correcoes_segunda_revisao_fase3.sql` não
tem relação com o teste `tests/0006_auditoria_repeatable_read.sql`, e a migration
`0007_correcoes_terceira_revisao_fase3.sql` não tem relação com o teste `tests/0007_dono_sem_bypassrls.sql`.

## Regras das migrations

1. **Nome.** Número de 4 dígitos, sublinhado e descrição em `snake_case`, sem acento. Exemplo:
   `0006_cadastro_produtos.sql`. O número nunca se repete e define a ordem de aplicação.
2. **Migration aplicada não se edita.** Depois de aplicada na homologação, qualquer correção vira uma
   migration nova. Editar o arquivo antigo faz os dois bancos divergirem do repositório.
3. **Sem `BEGIN` e `COMMIT` no arquivo.** Quem aplica (MCP do Supabase, `psql` com
   `--single-transaction` ou o script de schema) decide a transação. Transação dentro do arquivo quebra
   a aplicação atômica.
4. **Idempotente.** Toda migration roda duas vezes seguidas sem erro e sem mudar nada na segunda vez.
   Usar `create table if not exists`, `create or replace function` e `create or replace trigger`,
   `create index if not exists`, `drop policy if exists` seguido de `create policy`, blocos `do $$` com
   checagem em `pg_catalog` para papéis e constraints, `revoke all` seguido dos grants da tabela, e
   `insert ... on conflict do nothing` nas cargas.
5. **Toda tabela de negócio de `public` tem `tenant_id`** com chave estrangeira para `public.tenants` e
   `on delete cascade`. A exceção é a própria `tenants`, cuja chave é o `id`. **As tabelas do schema
   `plataforma` são a outra exceção:** guardam `tenant_id` sem chave estrangeira, porque precisam
   sobreviver à exclusão da conta.
6. **RLS ligada e forçada.** `enable row level security` e `force row level security` em toda tabela de
   `public` e de `plataforma`. O `force` faz a RLS valer também para o dono da tabela.
7. **Policies.** Toda tabela de `public` com `tenant_id` tem policy `<tabela>_tenant` para
   `notadual_app`, com `using` e `with check` comparando `tenant_id` com `(select app.tenant_atual())`.
   Toda tabela de `plataforma` tem policy para `notadual_plataforma`. Policies de `notadual_plataforma`
   em `public` se chamam `<tabela>_plataforma_<acao>`.
8. **Data API fechada.** `revoke all ... from anon, authenticated, service_role` em toda tabela. Nenhuma
   policy para `authenticated` por enquanto.
9. **Grants explícitos e mínimos.** `revoke all` dos papéis do NotaDual e depois só o necessário, tabela
   por tabela e, quando couber, coluna por coluna. `notadual_plataforma` nunca recebe `insert` em
   `public`. Função nova tem `revoke execute ... from public` e grant só para quem precisa.
10. **Funções com `set search_path = ''`** e nomes sempre qualificados com o schema. Nada de
    `security definer` exposto a `anon` ou `authenticated`. Função `security definer` de `app` ou
    `plataforma` precisa de dono superusuário ou com `BYPASSRLS` (no Supabase, o `postgres`), porque
    existe justamente para enxergar o que a RLS de quem chamou esconderia. A guarda de RLS confere.
11. **Comentários** explicam o porquê, em português, e as tabelas levam `comment on table`.

## Contexto da transação

O backend dos clientes conecta com `notadual_backend` e, em cada transação, faz:

```sql
set local role notadual_app;
select set_config('app.tenant_id', '<uuid do tenant>', true);
select set_config('app.user_id', '<uuid do usuário do JWT>', true);
```

O console da plataforma conecta com `notadual_backend_plataforma` e faz `set local role
notadual_plataforma` e `app.user_id` com o id do admin, sem `app.tenant_id`.

O `local` e o terceiro argumento `true` limitam o papel e os valores à transação, então uma conexão
devolvida ao pool não leva o papel, o tenant nem o usuário para a próxima requisição. Isso também
funciona com o pooler em modo transação, que não guarda estado de sessão. Sem contexto,
`app.tenant_atual()` devolve nulo e nenhuma linha aparece.

## Travas no banco

- **Situação da conta.** `notadual_app` só faz `insert (id, nome)` e `update (nome)` em `tenants`, sem
  delete. `situacao`, `situacao_motivo` e `exportacao_prazo_ate` só mudam pelo console. Conta suspensa
  ou cancelada exige `situacao_motivo`, e cancelada exige `exportacao_prazo_ate` igual ou posterior a
  `situacao_desde` (check `tenants_cancelado_prazo_ciclo_check`), então o prazo é sempre do
  cancelamento atual e cancelar com prazo no passado é recusado. `situacao_desde` é do banco. O console
  não tem update na coluna, e o trigger `tenants_situacao_desde` grava a hora (`clock_timestamp`)
  sempre que a situação muda e apaga `exportacao_prazo_ate` quando a conta sai de `cancelado`. Um novo
  cancelamento precisa mandar prazo novo. Como `now()` é o início da transação e fica antes de
  `situacao_desde`, o cancelamento sempre leva prazo futuro, e a antecipação vem numa mudança
  posterior.
- **Papéis.** `tenant_membros.papeis` aceita de 1 a 8 dos papéis `dono`, `gestor`, `emissor`, `caixa`,
  `vendedor`, `comercial`, `recebimento` e `contador`. `dono` não se combina com outro papel. O índice
  único parcial recusa o segundo dono. Toda conta tem sempre exatamente um dono. Os constraint triggers
  `tenants_exige_dono` (na criação da conta) e `tenant_membros_exige_dono` (em toda mudança de membro),
  conferidos no commit, recusam conta sem dono, então a conta e o dono são criados na mesma transação.
  A função `app.conta_exige_dono` é `security definer` para enxergar a conta mesmo que o
  `app.tenant_id` mude antes do commit, e recusa rodar se o dono dela não ignorar a RLS, em vez de
  deixar passar calada. A UF da empresa tem duas letras maiúsculas.
- **Transferência da propriedade.** Na mesma transação e com o `app.user_id` do dono atual, o dono se
  rebaixa primeiro e promove o novo dono depois. A ordem contrária esbarra no índice único, que não
  pode ser adiado.
- **Linha do dono.** O trigger `tenant_membros_protege_dono` só deixa o próprio dono (pelo
  `app.user_id`) criar, alterar ou remover uma linha com o papel `dono`. Exceções: o primeiro dono da
  conta e a cascata da exclusão da conta.
- **Exclusão de conta.** `notadual_plataforma` só apaga tenant `cancelado` com `exportacao_prazo_ate`
  vencido (comparado com `clock_timestamp()`, a mesma régua de `situacao_desde` e `dossie_gerado_em`) e
  que tenha linha em `plataforma.encerramentos` com `dossie_sha256` e `dossie_gerado_em` igual ou
  posterior a `situacao_desde`. Dossiê de um cancelamento anterior a uma reativação não vale. Se o
  cliente pedir a exclusão antes do fim do prazo, o console antecipa o prazo para a hora do banco
  (`now()` numa transação posterior ao cancelamento, ou `clock_timestamp()`) e registra
  `exportacao_prazo_antecipado` na auditoria. Cada ciclo de cancelamento tem encerramento próprio, e os antigos ficam como prova. Sem
  isso o delete afeta zero linhas. A cascata leva membros e empresas, e auditoria e encerramento ficam.
- **Auditoria.** `plataforma.auditoria` só aceita insert, em read committed. O banco preenche
  `ocorrido_em`, `posicao` (ordem da corrente, sem depender do relógio), `reter_ate` (o maior entre o
  informado e 5 anos), `hash_anterior` e `hash` (sha256 encadeado, com trava de sessão para
  serializar). Ação de `admin` sem `ator_user_id` recebe o `app.user_id`, e sem esse contexto o insert
  é recusado pelo check `auditoria_admin_ator_check`. As ações aceitas são `conta_suspensa`,
  `conta_reativada`, `conta_cancelada`, `dossie_gerado`, `conta_excluida`, `purga_executada`,
  `aviso_enviado`, `exportacao_prazo_antecipado` e `encerramento_abandonado`. Update e truncate são
  recusados e delete só passa depois de `reter_ate`, para todos os papéis do NotaDual e também para o
  dono da tabela enquanto os triggers estiverem ligados. A conferência da corrente segue a `posicao` e
  usa `plataforma.auditoria_calcular_hash`.
- **Encerramentos.** Um por ciclo de cancelamento. O índice único parcial
  `encerramentos_um_aberto_por_tenant_idx` deixa no máximo um encerramento aberto (sem dossiê, sem
  exclusão registrada e sem abandono) por conta. As datas são do banco. O trigger
  `encerramentos_registra_datas` grava `criado_em` no insert, `dossie_gerado_em` quando o
  `dossie_sha256` é preenchido e `abandonado_em` no abandono, sempre com `clock_timestamp`, e ignora o
  valor que vier do console. O dossiê sempre tem `reter_ate`, e o banco grava o maior entre o prazo
  informado e 5 anos depois da data real do dossiê, então o console pode mandar o prazo nulo ou exato.
  No insert sem dossiê, o prazo informado segue a mesma conta a partir da criação da linha. Depois de
  gravado o `dossie_sha256`, a linha congela, a não ser para preencher `excluido_em` uma única vez.
  `excluido_em` só existe em encerramento com dossiê (check `encerramentos_exclusao_exige_dossie_check`). O
  trigger de proteção roda antes do das datas (ordem alfabética), então mudar uma data de linha
  congelada é recusado, e não ignorado.
- **Abandono.** Quando a conta sai de `cancelado` antes do dossiê, o trigger
  `tenants_abandona_encerramento` marca `abandonado_em` no encerramento aberto dela. O console também
  pode marcar o abandono, uma vez. O abandono grava `reter_ate` de pelo menos 5 anos depois dele, o
  mesmo prazo do CDC usado no dossiê. A linha prova que o cancelamento foi iniciado e desfeito, e o
  prazo garante que os dados pessoais copiados para ela tenham data para sair. O encerramento
  abandonado congela por inteiro e nunca recebe dossiê. Delete só de encerramento com dossiê ou
  abandonado, e depois de `reter_ate`. Encerramento aberto não sai.
- **Limite das travas.** O dono das tabelas (o `postgres`) pode desligar um trigger e apagar as
  últimas linhas da auditoria, e o hash encadeado detecta mudança no meio da corrente, mas não a
  remoção do fim. Ancorar o último hash fora do banco, no dossiê ou num log externo, fica para uma
  fase futura.
- **Purga da auditoria (pendente).** A futura rotina de purga só apaga do começo da corrente, pela
  `posicao`, até a primeira linha ainda não vencida, e nunca abre buraco no meio. Antes de apagar, grava
  a própria linha (`purga_executada`) e registra em `alvo` a posição e o hash da última linha apagada.
  Essa linha vira a âncora da conferência, que passa a começar na primeira linha que sobrou e confere
  que o `hash_anterior` dela é o hash registrado na purga. Assim a tabela nunca fica vazia e o fim da
  corrente continua numa linha que existe. Uma purga que apagasse tudo faria a próxima inserção
  recomeçar a posição em 1 sem hash anterior, e o recomeço ficaria igual a uma remoção indevida.

## Testes e `schema.sql`

Requisito: Docker. A partir da raiz do repositório:

```bash
bash scripts/gerar-schema.sh
```

O script sobe um Postgres descartável, aplica o stub e as migrations **duas vezes** (prova de
idempotência), roda os testes `0001`, `0002`, `0004`, `0005`, `0006` e `0007`, roda a prova de sensibilidade
`0003` exigindo o erro `SENSIBILIDADE OK`, gera o `supabase/schema.sql` com `pg_dump --schema-only` dos
schemas `public`, `app` e `plataforma` e remove o container no fim, mesmo em caso de erro. O CI roda o
mesmo script e falha se o `schema.sql` versionado for diferente do gerado.

| Arquivo | O que prova |
|---|---|
| `tests/0000_stub_supabase_ci.sql` | Cria `anon`, `authenticated` e `service_role` no Postgres puro. No Supabase eles já existem |
| `tests/0001_guarda_rls.sql` | Toda tabela de `public` e `plataforma` tem RLS ligada e forçada e a policy do papel certo, toda view tem `security_invoker`, não existe materialized view, nenhum privilégio para os papéis da Data API, `notadual_app` sem acesso ao schema `plataforma`, e toda função `security definer` de `app` e `plataforma` com dono que ignora a RLS |
| `tests/0002_isolamento_tenants.sql` | O tenant A não lê, não altera, não apaga e não insere dados do tenant B, e vice versa. O cliente não muda a situação nem apaga a conta. Membro comum não mexe no dono. Segundo dono, papel inválido, dono combinado e UF inválida são recusados. A conta criada com dono passa e a conta sem dono é recusada no commit. A transferência da propriedade funciona e o dono não sai, não se rebaixa nem apaga todos os membros deixando a conta sem dono, nem quando o `app.tenant_id` muda para outra conta antes da checagem (motivo do `security definer`). Contexto que não é uuid dá erro e `notadual_backend` sem troca de papel não lê nada |
| `tests/0003_sensibilidade.sql` | Prova que o teste de isolamento detecta vazamento. **Sempre termina com erro** (ver o cabeçalho do arquivo), e o script exige que o erro seja `SENSIBILIDADE OK` |
| `tests/0004_guarda_papeis.sql` | Nenhum papel do NotaDual com SUPERUSER, BYPASSRLS, CREATEROLE, CREATEDB, REPLICATION ou INHERIT, nenhum grant com herança para eles, nenhuma admin option fora a do `postgres`, nenhum privilégio repassável, listas fechadas de membros diretos e indiretos, usuários de conexão sem privilégio direto e o console sem escrita além das colunas de situação |
| `tests/0005_plataforma_encerramento.sql` | O console lê todas as contas, não cria conta nem renomeia, muda a situação com motivo e não mexe em `situacao_desde`, só exclui conta cancelada com dossiê do cancelamento atual e prazo de exportação vencido (com cascata e a checagem de dono adiada disparada na hora), registra um encerramento por ciclo, recusa dois abertos na mesma conta e abandona o aberto quando a conta é reativada. O banco recusa alterar, apagar e truncar auditoria e encerramento, alterar ou apagar o abandonado dentro do prazo e apagar o recém criado. Confere que as datas do encerramento enviadas pelo console, passadas ou futuras, são ignoradas, o prazo do dossiê e do abandono, a posição e o hash encadeado da auditoria, o prazo mínimo e o ator preenchidos pelo banco e a recusa da ação de admin sem autor. Recusa cancelar com prazo de exportação no passado ou com o prazo do ciclo anterior, confere que a reativação apaga o prazo, que o banco completa o prazo de guarda do dossiê e do encerramento aberto e mantém o prazo maior informado, que exclusão registrada sem dossiê é recusada e que a auditoria aceita `exportacao_prazo_antecipado` e `encerramento_abandonado` |
| `tests/0006_auditoria_repeatable_read.sql` | A auditoria recusa insert em repeatable read. Fica num arquivo próprio porque o nível de isolamento só muda no começo da transação |
| `tests/0007_dono_sem_bypassrls.sql` | `app.conta_exige_dono` recusa rodar (`object_not_in_prerequisite_state`) quando o dono da função não ignora a RLS. Cria um papel temporário sem BYPASSRLS, passa a função para ele e desfaz tudo no fim, conferindo que o papel não sobrou. **Roda só no script e no CI**, onde o `postgres` é superusuário |

O `0005` termina com uma exceção proposital capturada dentro do próprio bloco, que desfaz tudo o que o
teste criou, inclusive auditoria e encerramento, que os triggers não deixam apagar antes do prazo. Por
isso ele pode rodar também no banco do Supabase sem deixar sobra. O `0006` precisa rodar numa transação
só, começando pelo próprio arquivo, e também não deixa sobra. O `0007` precisa criar papel e trocar o
dono da função, permissões que não foram conferidas no Supabase, e por isso não entra na lista da
homologação.

A prova de sensibilidade roda dentro do script, que guarda a saída e falha se o texto
`SENSIBILIDADE OK` não aparecer. Para rodar à mão num banco com as migrations, como a homologação,
aplicar o arquivo inteiro numa transação. O resultado esperado é o erro `SENSIBILIDADE OK`, que
confirma que a leitura cruzada foi detectada e que tudo foi desfeito.
