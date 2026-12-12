# NotaDual, README técnico

Documento para engenheiros que vão manter ou revisar o NotaDual. O README comercial está em
[`../README.md`](../README.md). As decisões de arquitetura ficam em [`adr/`](adr/), uma por arquivo.

> Situação: **fase 2 concluída no código, validação na VPS pendente**. As seções 2.1, 3.1, 11 e 14 descrevem o que já existe. As demais
> descrevem a arquitetura **planejada** e serão confirmadas ou corrigidas conforme as fases forem
> entregues.

---

## 1. Objetivo

Emitir NFe (55) e NFCe (65) no leiaute da Reforma Tributária (NT 2025.002 e seguintes, schemas PL_010h),
com:

- cálculo puro e testável de IBS, CBS e IS por item, com memória de cálculo persistida;
- validação local (XSD e regras de validação da Reforma) antes de qualquer transmissão;
- emissão idempotente, sem duplicidade de número nem de nota em caso de timeout;
- isolamento forte entre empresas (multi-tenant);
- ambientes de produção e homologação separados até o banco de dados.

## 2. Arquitetura planejada

**Monólito modular**: um único deploy, com módulos Maven de fronteira clara. Motivo e alternativas em
[ADR 0001](adr/0001-monolito-modular-java-spring.md).

```
notadual/
  backend/
    app/                 Spring Boot, API REST, segurança, escolha de ambiente
    identidade/          tenants, membros, papéis
    cadastro/            empresas, produtos, destinatários, naturezas de operação
    credencial/          certificado A1 e CSC (cofre)
    referencia/          cClassTrib, NCM, CFOP, CEST, IBGE, alíquotas, URLs SEFAZ, fontes e consolidador
    motor-tributario/    IBS, CBS e IS puros, sem I/O
    documento/           montagem, validação local, numeração
    sefaz-cliente/       java-nfe isolada, assinatura, mTLS, transmissão
    transmissao/         fila, worker, retentativa, idempotência
    evento/              cancelamento, CCe, inutilização
    impressao/           DANFE e DANFCe
  frontend/              React + Vite
  supabase/
    migrations/          NNNN_descricao.sql idempotentes
    schema.sql           estrutura atual, sempre atualizada
    seed/                tabelas públicas (sem dado de cliente)
  deploy/
    docker-compose.yml   backend atrás de proxy reverso (Dokploy), sem porta publicada, endurecido
  schemas/PL_010h/       XSD oficiais
  docs/                  README-TECNICO.md, ADRs
```

Regras de dependência entre módulos:

- `motor-tributario` não faz I/O: recebe dados, devolve resultado e memória de cálculo. Isso permite
  testar contra a calculadora oficial sem banco nem rede.
- `sefaz-cliente` é o único módulo que conhece a biblioteca java-nfe (ver gargalo de `javax` e `jakarta`).
- `credencial` é o único módulo que decifra certificado e CSC.

### 2.1 Estrutura real (fase 2)

Só existem os módulos que a fase precisa. Os demais nascem na fase em que ganham código, para não
manter módulo vazio.

```
notadual/
  backend/
    pom.xml              POM pai, Spring Boot 4.2.0, Java 21, versões fixas do JAXB javax
    Dockerfile           build multi-stage, runtime JRE 21, usuário sem root (UID 10001), healthcheck
    sefaz-cliente/       única dependência da java-nfe 4.3.3
      CertificadoA1             abre o PFX, zera a senha, expõe só titular e validade
      ConfiguracaoSefazFactory  monta a configuração da java-nfe e recusa produção nesta fase
      ServicoStatusSefaz        consulta NfeStatusServico4 e devolve cStat, xMotivo e latência
    app/                 Spring Boot (web MVC, Actuator, validation)
      config/                   CORS por variável, cabeçalhos de segurança
      diagnostico/              ConsultaStatusSefazRunner (etapa 2 do teste da VPS)
  frontend/              React 19, TypeScript, Vite 8, Tailwind 4, shadcn/ui (Radix), React Router 8
    src/ambiente/        EnvProvider, faixa de homologação e chave de troca com confirmação
    src/components/      app shell, StatusBadge, estado vazio e componentes do shadcn/ui
    src/lib/             ambiente pela rota e cliente HTTP com o header X-NotaDual-Ambiente
    src/paginas/         início, listas vazias, placeholders e 404
    src/rotas/           menu e rotas gerados da mesma lista
    src/tema/            claro, escuro e sistema
  deploy/docker-compose.yml  backend para o Dokploy, sem porta publicada (ADR 0008)
  schemas/PL_010h/       XSD oficiais, copiados também para a imagem Docker
  .github/workflows/     ci.yml (backend e frontend) e seguranca.yml (gitleaks)
  .dockerignore          contexto do build só com backend e schemas
```

## 3. Stack e motivo

| Camada | Escolha | Motivo |
|---|---|---|
| Backend | Java 21, Spring Boot 4, Maven multi-módulo | XMLDSig, C14N e mTLS com certificado A1 por cliente são maduros na JVM. Reaproveita bibliotecas MIT do ecossistema NFe. Versão em [ADR 0007](adr/0007-versao-spring-boot-e-isolamento-java-nfe.md) |
| Frontend | React, TypeScript, Vite (SPA), shadcn/ui, Tailwind, TanStack Table, React Hook Form e Zod | SPA simples, já que a regra fica no backend. Componentes ficam no repositório, sem lock-in. [ADR 0004](adr/0004-frontend-react-vite.md) |
| Banco | Supabase Postgres, um projeto para produção e outro para homologação | RLS nativa, Auth com Google e Storage privado. [ADR 0002](adr/0002-supabase-dois-projetos-prod-homolog.md) |
| Arquivos | Supabase Storage privado, com URL assinada de curta duração | XML e PDF fora do banco, que tem limite de tamanho no plano grátis |
| Fila | Tabela `jobs` com `FOR UPDATE SKIP LOCKED` | Sem serviço extra e na mesma transação do documento |
| Hospedagem | VPS no Brasil com Dokploy (Docker e Traefik com HTTPS automático), um serviço de teste e um de produção, a partir de `deploy/docker-compose.yml` ([ADR 0008](adr/0008-deploy-com-dokploy-e-traefik.md)). Frontend em CDN estática | JVM sempre ligada, sem cold start na NFCe. IP brasileiro evita bloqueio de IP estrangeiro em algumas SEFAZ |
| CI | GitHub Actions | Build, testes, gitleaks, acessibilidade e conferência do `schema.sql` |

### 3.1 Versões em uso (fase 2)

| Item | Versão | Observação |
|---|---|---|
| Java | 21 (LTS) | Imagem `eclipse-temurin:21-jre-noble` |
| Spring Boot | 4.2.0 | Spring Framework 7.1, Tomcat embutido, Jackson 3 no Boot e Jackson 2 na java-nfe |
| java-nfe | 4.3.3 | Com java-certificado 3.17, Axis2 1.7.5 e JAXB javax 2.3.1. Traz os schemas dos eventos novos da reforma (211122, 211134, 412150, 412154). A impressão da biblioteca (Thymeleaf, PDFBox, ZXing) fica excluída do build, ver ADR 0007 |
| JUnit | 6.1 | Gerenciado pelo Boot |
| Maven | 3.9 ou mais novo | Exigido pelo enforcer, com Java 21 ou mais novo |
| Node e npm | 22 e 10 | |
| React | 19.3 | Com React Router 8.5 |
| Vite e TypeScript | 8.4 e 7.0 | Lint com oxlint, testes com Vitest 5 e Testing Library |
| Tailwind CSS e shadcn/ui | 4.3 e 4.24 (CLI) | Estilo `radix-nova`, componentes copiados para `src/components/ui` |

### 3.2 Como rodar os testes

| O quê | Comando | Onde |
|---|---|---|
| Backend inteiro | `mvn -B verify` | `backend/` (JDK 21 no `JAVA_HOME`) |
| Só um módulo | `mvn -pl sefaz-cliente test` | `backend/` |
| Só uma classe | `mvn -pl sefaz-cliente test -Dtest=AssinaturaJavaNfeTest` | `backend/` |
| Frontend | `npm test`, `npm run lint` e `npm run build` | `frontend/` |
| Imagem | `docker build -f backend/Dockerfile -t notadual-backend .` | raiz |

Nenhum teste acessa a SEFAZ. O certificado usado nos testes é autoassinado e gerado na hora pelo
`keytool` do JDK, com senha aleatória. A consulta real com o certificado A1 é o diagnóstico da seção
14, rodado manualmente na VPS.

## 4. Fluxo de emissão idempotente (resumo)

1. `POST /documentos` com o header `Idempotency-Key`. A mesma chave devolve o mesmo resultado.
2. O motor calcula IBS, CBS e IS, e a validação local roda (XSD e regras da Reforma).
3. O número é reservado de forma atômica: `UPDATE series SET proximo = proximo + 1 ... RETURNING`.
4. O documento fica PRONTO e um job entra na fila, na mesma transação.
5. O worker monta, assina, valida de novo e envia em modo síncrono.
6. Timeout ou erro 5xx leva o documento ao estado **INCERTA**. Antes de qualquer reenvio o worker
   consulta a SEFAZ pela mesma chave de acesso. Número novo nunca é gerado nesse caso.
7. Duplicidade (cStat 204 e 539) recupera o protocolo da nota já autorizada.
8. Na autorização, o `procNFe` vai para o Storage e o sha256 fica no banco.
9. Rejeição definitiva não é retentada. Falha de rede usa backoff exponencial com limite.
10. Circuit breaker por UF e consulta de status do serviço antes do envio, para não insistir numa SEFAZ
    fora do ar nem provocar bloqueio por consumo indevido (cStat 656).

## 5. Multiempresa com RLS

- Toda tabela de negócio tem `tenant_id`.
- O backend abre a transação com `SET LOCAL app.tenant_id`. Esse contexto vale **apenas para o papel do
  backend**, que é o único que conecta ao banco por JDBC.
- Para o papel `authenticated` do Supabase (o usuário logado chamando o banco direto), as policies de RLS
  usam **só `auth.uid()`** junto com a associação em `tenant_membros`. Elas nunca leem `app.tenant_id`,
  porque qualquer cliente conectado pode definir uma variável de sessão e se passar por outra empresa.
- Nenhuma função `SECURITY DEFINER` e nenhum acesso a `set_config` ficam expostos aos papéis `anon` e
  `authenticated`. Função desse tipo, quando existir, tem o `EXECUTE` revogado de `PUBLIC`, `anon` e
  `authenticated`.
- A API é a primeira barreira e a RLS é a segunda. Um bug na API não basta para vazar dados.
- As tabelas `certificados` e `csc` não têm policy para o papel `authenticated`. Só o papel do backend
  as lê.
- Um teste automatizado prova que a empresa A não lê dados da empresa B.

## 6. Produção e homologação

- Dois datasources no backend, um por projeto de banco.
- O frontend informa o ambiente pela rota (`/h/...`) e por um header. O backend recusa a requisição se
  os dois divergirem.
- O `tpAmb` e a URL da SEFAZ vêm **do datasource no servidor**, nunca do navegador.
- O banco de homologação tem `CHECK (tp_amb = 2)` nos documentos. Mesmo com bug, não grava nota de
  produção.
- Sinais visuais na homologação: faixa magenta fixa, borda, `[HOMOLOG]` no título da aba e marca
  d'água "SEM VALOR FISCAL" no DANFE.

## 7. Cofre de certificado

Detalhes em [ADR 0003](adr/0003-cofre-certificado-envelope-aes-gcm.md).

- PFX e senha guardados cifrados em `bytea`, por empresa.
- AES-256-GCM com IV de 12 bytes e tag de 128 bits.
- **Envelope**: cada certificado tem sua própria chave de dados (DEK), aleatória. A DEK é cifrada por
  uma chave mestra (KEK) que fica fora do banco, como segredo do servidor, e tem versão (`kek_versao`)
  para rotação.
- **AAD** com `tenant_id` e `certificado_id`: o dado cifrado de uma empresa não decifra em outra linha.
- O certificado é aberto só no worker, em cache curto por empresa, e nunca aparece em log nem em
  resposta da API.
- O upload valida na hora: abre o PFX, confere o CNPJ com a empresa e mostra a validade.

## 8. Banco por migrations idempotentes

- Toda mudança é primeiro um arquivo `supabase/migrations/NNNN_descricao.sql`.
- As migrations são idempotentes: `CREATE TABLE IF NOT EXISTS`, `CREATE OR REPLACE`, blocos `DO $$`
  com `IF NOT EXISTS` para policies, constraints e índices, e `INSERT ... ON CONFLICT DO NOTHING`.
- Toda migration roda duas vezes seguidas sem erro na homologação antes de ir para a produção.
- `supabase/schema.sql` é regenerado a cada migration. O CI falha se ele divergir do banco de
  homologação.
- Credenciais de banco e tokens de ferramentas ficam em variáveis de ambiente, nunca em arquivo
  versionado. O modelo de nomes está em `.env.example`.

## 9. Schemas oficiais

Os XSD ficam em `schemas/<pacote>/`, uma pasta por pacote de liberação (PL). Um PL novo vira uma pasta
nova, e a troca de versão no código é uma mudança explícita e revisável. Índice em
[`../schemas/README.md`](../schemas/README.md).

## 10. Fases

| Fase | Branch | Bloco | Situação |
|---|---|---|---|
| 0 | `update/estrutura-inicial-repositorios` | Repositórios, `.gitignore`, gitleaks, READMEs, ADRs, XSD | **Concluída** |
| 1 | `update/licenca-source-available` | Licença, `NOTICE`, guias de contribuição e segurança, código de conduta, modelos de issue e PR | **Concluída** |
| 2 | `feat/esqueleto-backend-frontend` | Maven multi-módulo, Vite, CI, java-nfe com Jakarta, deploy na VPS, status da SEFAZ | **Concluída** no código. Falta rodar na VPS (seção 14) |
| 3 | `feat/banco-multi-tenant-rls` | Projetos de banco, migrations, RLS e `schema.sql` | Planejada |
| 4 | `feat/login-google-modo-homologacao` | Auth com Google, dois datasources, rota `/h/` | Planejada |
| 5 | `feat/empresa-certificado-csc` | Empresa, cofre do A1 e do CSC, séries, papéis | Planejada |
| 6 | `feat/tabelas-fiscais-referencia` | Tabelas `ref_*` e `fonte_*`, cargas e consolidador | Planejada |
| 7 | `feat/motor-ibs-cbs` | Motor puro de IBS, CBS e IS com memória de cálculo | Planejada |
| 8 | `feat/emissao-nfe` | Emissão de NFe, fila, INCERTA, Storage | Planejada |
| 9 | `feat/emissao-nfce-qrcode-v3` | NFCe e QR Code v3 | Planejada |
| 10 | `feat/eventos-cancelamento-cce-inutilizacao` | Cancelamento, CCe e inutilização | Planejada |
| 11 | `feat/danfe-danfce` | DANFE e DANFCe com campos da Reforma | Planejada |
| 12 | `feat/teste-homologacao-nfe-nfce-ibs-cbs` | Teste real em homologação com comparação de cálculo | Planejada |
| 13 | `feat/contingencia` | SVC na NFe e offline na NFCe | Planejada |
| 14 | `feat/distribuicao-dfe-manifestacao` | Notas recebidas por NSU e manifestação | Planejada |
| 15 | `feat/fonte-imendes` | Fonte fiscal paga plugável | Planejada |
| 16 | `update/producao-e-observabilidade` | Produção, logs, métricas, backup | Planejada |

Licença e documentos da comunidade (fase 1): [`LICENSE`](../LICENSE) com o texto oficial da PolyForm
Noncommercial 1.0.0, [`NOTICE`](../NOTICE) com o Required Notice e as licenças MIT de terceiros,
[`CONTRIBUTING.md`](../CONTRIBUTING.md), [`SECURITY.md`](../SECURITY.md),
[`CODE_OF_CONDUCT.md`](../CODE_OF_CONDUCT.md) e os modelos em `.github/`. Toda dependência nova que
exija aviso de licença precisa entrar no `NOTICE` no mesmo pull request.

Toda fase termina com READMEs atualizados, `schema.sql` atualizado quando mexer no banco, build e testes
verdes.

## 11. Gargalos conhecidos

| Gargalo | Impacto | Mitigação |
|---|---|---|
| Supabase grátis pausa o projeto depois de uma semana sem uso | Ambiente fora do ar na primeira requisição | Aceitável em demonstração. Com cliente real, migrar a produção para o plano pago |
| Supabase grátis tem 500 MB de banco e não tem PITR | Banco cheio e sem restauração pontual | XML e PDF no Storage, monitorar tamanho, backup lógico agendado |
| JVM em VPS pequena | Memória disputada entre API e worker | Heap ajustado, concorrência do worker limitada por empresa |
| SEFAZ instável | Timeout, lentidão e risco de duplicidade | Estado INCERTA, consulta antes de reenviar, backoff e circuit breaker por UF |
| Bloqueio por consumo indevido (cStat 656) | IP bloqueado temporariamente | Limite de consultas por chave e por CNPJ |
| java-nfe usa `javax.xml.bind` e o Spring Boot usa `jakarta` | Conflito de classes no classpath | **Resolvido na fase 2.** Os pacotes são diferentes e convivem. JAXB javax fixado em 2.3 no POM pai, biblioteca isolada no `sefaz-cliente` e provada por testes ([ADR 0007](adr/0007-versao-spring-boot-e-isolamento-java-nfe.md)) |
| `Assinar` da java-nfe guarda chave privada em campo estático | Duas empresas assinando ao mesmo tempo podem trocar a chave | Serializar ou reescrever a assinatura no `sefaz-cliente` antes da fase 8 |
| Java 21 recusa RSA SHA1 na validação segura de XMLDSig | Conferir a assinatura do retorno da SEFAZ falha | Desligar a validação segura só no contexto que confere assinatura da SEFAZ. A assinatura do NotaDual não é afetada |
| java-nfe e java-certificado registram XML e CNPJ em INFO | Dado fiscal e pessoal no log | Pacotes `br.com.swconsultoria`, Axis2 e httpclient cortados em WARN no `application.yml`, com teste |
| Dependências antigas da java-nfe (Axis2 1.7.5, commons-httpclient 3.1, commons-io 2.1, Woodstox 4.2) | Vulnerabilidades conhecidas em bibliotecas transitivas | `xalan` excluído. Falta análise de dependências no CI e avaliar trocar a camada SOAP |
| Certificado registrado como protocolo HTTPS global da JVM (modo padrão da java-certificado) | Uma empresa usar o certificado de outra | `CertificadoA1` liga o modo multithreading, com cliente HTTP por certificado |
| Senha do PFX como `String` na java-certificado | Cópia da senha na memória até o coletor de lixo | Senha circula como `char[]` e é zerada. A cópia `String` exigida pela biblioteca fica registrada aqui |
| SEFAZ que pede para não fixar IP | Falha quando o IP do webservice muda | O cliente sempre resolve pelo DNS e nunca guarda IP |

## 12. Melhorias futuras

- Agente local para NFCe quando o caixa fica sem internet, além da contingência offline.
- Fila dedicada (pgmq ou similar) se a tabela `jobs` virar gargalo.
- Separar o worker em processo próprio se a emissão disputar recursos com a API.
- Armazenar a KEK num serviço de gerenciamento de chaves (KMS ou HSM) em vez de variável de ambiente.
- Distribuição de DFe e manifestação com agendamento por empresa.
- Métricas por UF e por cStat para antecipar instabilidade da SEFAZ.

## 13. ADRs

| Número | Decisão |
|---|---|
| [0000](adr/0000-modelo.md) | Modelo de ADR |
| [0001](adr/0001-monolito-modular-java-spring.md) | Monólito modular em Java e Spring Boot |
| [0002](adr/0002-supabase-dois-projetos-prod-homolog.md) | Supabase com dois projetos, produção e homologação |
| [0003](adr/0003-cofre-certificado-envelope-aes-gcm.md) | Cofre de certificado com envelope AES-GCM |
| [0004](adr/0004-frontend-react-vite.md) | Frontend em React e Vite |
| [0005](adr/0005-repositorio-publico-e-privado.md) | Repositório público e repositório privado |
| [0006](adr/0006-licenca-polyform-noncommercial.md) | Licença PolyForm Noncommercial 1.0.0 (source-available) |
| [0007](adr/0007-versao-spring-boot-e-isolamento-java-nfe.md) | Spring Boot 4.2 e isolamento da java-nfe no `sefaz-cliente` |
| [0008](adr/0008-deploy-com-dokploy-e-traefik.md) | Deploy com Dokploy e Traefik, com ambientes de teste e produção |

## 14. Backend na fase 2

**Configuração.** Tudo por variável de ambiente (modelo em [`../.env.example`](../.env.example)).
Perfis `local` (padrão, CORS para `http://localhost:5173`) e `prod` (sem valor padrão para CORS e
pasta de schemas, para falhar cedo se faltar variável, e com `X-Forwarded-*` do proxy). Não há banco
nesta fase e nenhum starter puxa datasource, então não foi preciso excluir autoconfiguração.

**Superfície exposta.** Só `GET /actuator/health`, que devolve apenas `{"status":"UP"}`, sem
componentes, detalhes nem grupos. Erros não trazem mensagem, pilha nem nome de exceção. Toda resposta
leva `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Content-Security-Policy`
(`default-src 'none'`), `Permissions-Policy` e `Cache-Control: no-store`, e `Strict-Transport-Security`
quando a requisição chega por HTTPS. CORS só para as origens de `NOTADUAL_CORS_ORIGENS`, com o header
`X-NotaDual-Ambiente` liberado.

**Diagnóstico de status da SEFAZ.** O `ConsultaStatusSefazRunner` só existe com
`notadual.diagnostico.status-sefaz=true`. Lê `NOTADUAL_CERT_ARQUIVO`, `NOTADUAL_CERT_SENHA` e
`NOTADUAL_UF`, consulta o `NfeStatusServico4` em homologação e encerra com código 0 (cStat 107), 1
(outro cStat, retorno de outro ambiente ou falha de comunicação) ou 2 (configuração inválida:
variável faltando, arquivo ilegível, senha errada, PFX inválido, certificado vencido ou UF inválida).
Separar o 2 do 1 diz a quem opera se o problema está no servidor ou na rede e na SEFAZ. No log saem só
titular e validade do certificado, cStat, xMotivo e latência. Os bytes do PFX são zerados logo depois
de o certificado ser aberto.

```bash
docker run --rm \
  -v /caminho/seguro/a1.pfx:/run/certificado/a1.pfx:ro \
  -e NOTADUAL_CERT_ARQUIVO=/run/certificado/a1.pfx -e NOTADUAL_CERT_SENHA -e NOTADUAL_UF=SP \
  -e NOTADUAL_CORS_ORIGENS=https://app.exemplo.com.br \
  notadual-backend --spring.main.web-application-type=none --notadual.diagnostico.status-sefaz=true
```

**O que os testes provam** (39 no backend e 40 no frontend na entrega da fase 2, depois da revisão final):

- a configuração da java-nfe é montada com o certificado, recusa produção e UF inválida e zera a senha
  mesmo em erro, sem a senha aparecer na mensagem;
- sem rede, o JAXB javax monta e lê o XML de status, a URL de homologação de SP é resolvida e o stub do
  Axis2 é criado com o cliente HTTPS do certificado, tudo no Java 21 com o Spring Boot 4 no classpath;
- a assinatura da java-nfe num evento de cancelamento é enveloped, com C14N inclusiva e RSA SHA1, confere
  com a chave pública do certificado pela API padrão do JDK, deixa de conferir se o conteúdo muda e o XML
  assinado passa no XSD oficial `envEventoCancNFe_v1.00.xsd` do PL_010h;
- a leitura do retorno pela java-nfe não resolve entidade externa (XXE). O JAXB 2.3 recusa pelo
  `accessExternalDTD`;
- o health devolve só o status, os outros endpoints do Actuator não existem, os cabeçalhos de segurança
  estão presentes, o CORS recusa origem não configurada e o log INFO da java-nfe não chega ao console;
- o diagnóstico imprime o esperado e nunca a senha nem o caminho do certificado, e senha errada ou PFX
  inválido saem com o código 2;
- a trava de produção tem duas camadas: a fábrica recusa produção e o serviço confere o ambiente de novo
  imediatamente antes da rede, então uma configuração trocada para produção depois de criada é recusada
  sem chamada. Retorno com `tpAmb` diferente de 2 e erro inesperado da biblioteca viram
  `SefazClienteException` sem detalhe sensível na mensagem;
- o teste de arquitetura `IsolamentoJavaNfeTest` (ArchUnit) quebra o build se uma classe do `app` usar
  `br.com.swconsultoria` direto.

## 15. Frontend na fase 2

Detalhes e comandos em [`../frontend/README.md`](../frontend/README.md).

- **App shell** com menu lateral recolhível (Início, Documentos, Emitir, Eventos, Cadastros, Status
  SEFAZ, Configurações), topo com trilha de navegação, espaço da busca `Ctrl+K` (por enquanto só avisa
  que chega depois), chave de ambiente e troca de tema. Cada item do menu tem página com estado vazio,
  e há página 404.
- **Ambiente pela rota.** Rotas normais são produção e `/h/` é homologação. O `EnvProvider` aplica
  `data-env="homolog"` no `<html>`, `[HOMOLOG]` no título da aba, faixa magenta fixa de 32px sem botão
  de fechar e borda de 4px. A troca de ambiente sempre passa por modal de confirmação e mantém a mesma
  tela. O cliente HTTP envia `X-NotaDual-Ambiente` com `producao` ou `homologacao`, para o backend
  conferir na fase 4. O `tpAmb` continua decidido só pelo servidor. A rota `/h` diferencia maiúsculas
  (`caseSensitive`), para `/H/...` não abrir a árvore de homologação com o header de produção, e o
  cliente HTTP aceita resposta sem corpo sem quebrar.
- **Tokens de design** em CSS variables (`--primary`, `--bg`, `--surface`, `--text`, `--muted`,
  `--border`, `--status-*`, `--env-homolog`) com valores para claro e escuro. Os nomes do shadcn/ui
  apontam para esses tokens.
- **Status de documento** num mapa único usado pelo `StatusBadge`, sempre com ícone e texto.
- **Acessibilidade.** Skip link, foco visível em todo elemento, `aria-current` na trilha, `aria-pressed`
  na chave de ambiente, `aria-expanded` no menu e região de notificações com `aria-live`. Animações
  respeitam `prefers-reduced-motion`. O axe no CI fica para quando houver telas com conteúdo.
