# NotaDual

**A nota do IVA dual.** Emissor web de NFe (modelo 55) e NFCe (modelo 65) feito desde o início para a
Reforma Tributária, com IBS, CBS e Imposto Seletivo calculados, explicados e validados antes de chegar à SEFAZ.

> Situação atual: **fase 3 em andamento** (banco multiempresa com isolamento por empresa, começando pelo
> banco de homologação). Ainda não emite notas. Veja [Situação do projeto](#situação-do-projeto).

---

## O que é

O NotaDual é um SaaS multiempresa para emitir documentos fiscais eletrônicos no leiaute da Reforma
Tributária (grupos IBSCBS e IS, cClassTrib, CST do IBS e da CBS, totais do grupo W03). O nome vem do
**IVA dual**, o modelo criado pela reforma com dois tributos sobre o consumo: o IBS, de estados e
municípios, e a CBS, da União.

## Para quem

- Empresas do regime normal, que já precisam destacar IBS e CBS na nota.
- Empresas do Simples Nacional e MEI, que entram na obrigação a partir de janeiro de 2027.
- Contadores e consultores que precisam conferir o cálculo de cada item.
- Equipes de TI que querem um emissor com regras claras e código visível para leitura.

## Diferenciais

- **IVA dual de verdade.** IBS, CBS e IS calculados por item, com redução de alíquota, diferimento e
  crédito presumido conforme o cClassTrib, e os totais conferidos antes do envio.
- **Memória de cálculo.** Cada item mostra a base, a alíquota de cada ente, as reduções aplicadas e o
  arredondamento. Você vê de onde saiu cada centavo.
- **Modo homologação.** Uma chave troca o sistema para o ambiente de testes da SEFAZ, com banco
  separado e sinalização visual forte, para treinar e validar sem risco de emitir nota com valor fiscal.
- **Tabelas fiscais atualizadas.** cClassTrib, alíquotas, NCM, CFOP, CEST e municípios carregados de
  fontes públicas oficiais e atualizados automaticamente, com registro de cada mudança.
- **Validação antes do envio.** Schema oficial (XSD) e regras de validação da Reforma conferidos
  localmente, para a rejeição aparecer na tela com explicação simples, e não só o código da SEFAZ.
- **Sem nota duplicada.** Emissão idempotente: se a SEFAZ demorar a responder, o sistema consulta a
  nota antes de tentar de novo, sem gastar número novo.
- **Certificado protegido.** O certificado A1 é guardado cifrado, separado por empresa, e só é aberto
  no momento da assinatura.

## Situação do projeto

| Item | Situação |
|---|---|
| Fase atual | **Fase 3 em andamento**: banco multiempresa com isolamento por empresa (RLS), aplicado primeiro no banco de homologação |
| O que já existe | Banco com contas, membros e empresas separados por cliente, com testes automáticos que provam que um cliente não lê nem altera os dados de outro. Cada pessoa pode ter vários papéis (dono, gestor, emissor, caixa, vendedor, comercial, recebimento e contador) e cada conta tem sempre um único dono, protegido pelo próprio banco, que só sai passando a propriedade para outra pessoa. Base do console da plataforma no banco, com papel separado, que pode suspender, reativar e cancelar contas, mas só consegue excluir uma conta cancelada depois de gerado o dossiê daquele cancelamento e vencido o prazo de exportação. Auditoria da plataforma com hash encadeado, guardada por 5 anos, que nenhum usuário do NotaDual consegue alterar ou apagar antes do prazo. Usuários de banco próprios para o backend, sem poder de administração. Backend Java 21 com Spring Boot 4 e health check, cliente da SEFAZ que assina XML e consulta o status do serviço em homologação, imagem Docker, frontend com menu, tema claro e escuro e modo homologação pela rota, CI com build, testes e conferência do banco. Antes disso: proteção contra segredos, ADRs, schemas oficiais PL_010h, licença e guias |
| Banco de homologação | Migrations 0001 a 0007 aplicadas e testadas em 25/12/2026 |
| O que ainda não existe | Emissão de notas, login, telas de cadastro de empresa e certificado, telas do console da plataforma e geração do dossiê |

Esta seção é atualizada ao fim de cada fase.

## Como rodar localmente

Requisitos: JDK 21, Maven 3.9, Node 22 e npm 10. Docker é opcional, exceto para os testes do banco.

**Backend**, na pasta `backend/`:

```bash
mvn install                                   # compila, roda os testes e instala os módulos
mvn -pl app spring-boot:run                   # sobe em http://localhost:8080
curl http://localhost:8080/actuator/health    # {"status":"UP"}
```

Sem perfil informado, o backend usa o perfil `local`, que libera o CORS para o frontend em
`http://localhost:5173`. As variáveis aceitas estão em [`.env.example`](.env.example).

**Frontend**, na pasta `frontend/`:

```bash
npm ci
npm run dev       # http://localhost:5173 (produção) e http://localhost:5173/h (homologação)
npm test
```

**Imagem Docker do backend**, a partir da raiz do repositório:

```bash
docker build -f backend/Dockerfile -t notadual-backend .
docker run --rm -p 8080:8080 -e NOTADUAL_CORS_ORIGENS=http://localhost:5173 notadual-backend
```

**Banco**, a partir da raiz do repositório (precisa de Docker):

```bash
bash scripts/gerar-schema.sh   # aplica as migrations duas vezes, roda os testes do banco e gera supabase/schema.sql
```

Regras das migrations em [`supabase/README.md`](supabase/README.md).

Detalhes de cada parte no [README técnico](docs/README-TECNICO.md).

## Roteiro

O roteiro tem duas trilhas. A **trilha A** é o MVP, que vem primeiro e termina com uma nota convertida
para IBS e CBS autorizada na SEFAZ de homologação. A **trilha B** completa o sistema.

| Fase | Entrega |
|---|---|
| 0 | Estrutura inicial dos repositórios e proteção contra segredos |
| 1 | Licença, aviso de terceiros e guias de contribuição e segurança |
| 2 | Esqueleto do backend e do frontend, CI e primeiro contato com a SEFAZ de homologação |

**Trilha A, MVP**

| Fase | Entrega |
|---|---|
| 3 | Banco multiempresa com isolamento por cliente, papéis, console da plataforma e encerramento seguro |
| 4 | Login com Google e modo homologação |
| 5 | Cadastro da empresa e certificado A1 |
| 6 | Tabelas fiscais mínimas da Reforma |
| 7 | Motor de cálculo do IBS, da CBS e do IS |
| 8 | Conferidor de XML, com conversão da nota para IBS e CBS |
| 9 | Emissão em homologação da NFe convertida |
| 10 | Console da plataforma, exportação de XML e dossiê de encerramento |
| 11 | Produção mínima |

**Trilha B, sistema completo**

| Fase | Entrega |
|---|---|
| 12 | Perfil fiscal da empresa (MEI, Simples, lucro presumido e lucro real), CSC e gestão de membros |
| 13 | Produtos e tributação de mercadorias |
| 14 | Emissão de NFe pela tela |
| 15 | Precificação e consulta de preço |
| 16 | PDV e NFCe com QR Code v3 |
| 17 | Cancelamento, carta de correção e inutilização |
| 18 | DANFE e DANFCe |
| 19 | Teste completo em homologação com IBS e CBS |
| 20 | Contingência |
| 21 | Notas recebidas, manifestação e entrada de mercadoria |
| 22 | API pública e servidor MCP |
| 23 | Fonte fiscal paga opcional |
| 24 | CTe, entrada e emissão |
| 25 | MDFe, se houver pedido |
| 26 | Produção e observabilidade |

Detalhes técnicos de cada fase estão no [README técnico](docs/README-TECNICO.md).

## Licença

O NotaDual é **source-available**, sob a **[PolyForm Noncommercial License 1.0.0](LICENSE)**.

- **Pode:** ver, estudar, modificar e usar o código para fins não comerciais, como uso pessoal, estudo,
  pesquisa e testes, e o uso por instituições de ensino, organizações beneficentes e de pesquisa pública
  e órgãos de governo, nos termos da licença.
- **Não pode:** vender, oferecer como serviço pago nem usar comercialmente de nenhuma outra forma, o que
  inclui uma empresa usar o NotaDual para emitir as próprias notas. Para isso é preciso pedir uma
  licença comercial ao autor.

Isso **não é "open source"** pela definição da OSI, porque a licença restringe o uso comercial. Dizemos
isso com essas palavras para não haver dúvida.

- Texto oficial, que é o que vale: [`LICENSE`](LICENSE).
- Resumo não oficial em português: [`LICENCA-EM-PORTUGUES.md`](LICENCA-EM-PORTUGUES.md).
- Aviso de copyright e licenças das bibliotecas de terceiros (MIT) e origem dos schemas oficiais:
  [`NOTICE`](NOTICE).
- Motivo da escolha: [ADR 0006](docs/adr/0006-licenca-polyform-noncommercial.md).

## Como contribuir

Issues e pull requests são bem-vindos. Leia o [`CONTRIBUTING.md`](CONTRIBUTING.md) antes de começar:
ele explica o formato de branches e commits, os hooks que barram segredos e a obrigação de testes.
Toda participação segue o [Código de Conduta](CODE_OF_CONDUCT.md).

**Nunca cole XML real, CNPJ, CPF, chave de acesso, certificado ou senha em issues e pull requests.**
Use dados fictícios.

## Segurança

Encontrou uma vulnerabilidade? **Não abra issue pública.** Use o reporte privado de vulnerabilidades do
GitHub (aba Security, opção Report a vulnerability), conforme o [`SECURITY.md`](SECURITY.md).
