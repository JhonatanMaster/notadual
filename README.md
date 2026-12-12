# NotaDual

**A nota do IVA dual.** Emissor web de NFe (modelo 55) e NFCe (modelo 65) feito desde o início para a
Reforma Tributária, com IBS, CBS e Imposto Seletivo calculados, explicados e validados antes de chegar à SEFAZ.

> Situação atual: **fase 2 concluída no código, validação na VPS pendente** (esqueleto do backend e do frontend). Ainda não emite notas. Veja
> [Situação do projeto](#situação-do-projeto).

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
| Fase atual | **Fase 2 concluída no código, validação na VPS pendente** (esqueleto do backend e do frontend). Próxima: fase 3, banco multiempresa |
| O que já existe | Backend Java 21 com Spring Boot 4 e health check, cliente da SEFAZ que assina XML e consulta o status do serviço em homologação, imagem Docker, frontend com menu, tema claro e escuro e modo homologação pela rota, CI com build e testes. Antes disso: proteção contra segredos, ADRs, schemas oficiais PL_010h, licença e guias |
| O que ainda não existe | Emissão de notas, banco de dados, login, cadastro de empresa e certificado |

Esta seção é atualizada ao fim de cada fase.

## Como rodar localmente

Requisitos: JDK 21, Maven 3.9, Node 22 e npm 10. Docker é opcional.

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

Detalhes de cada parte no [README técnico](docs/README-TECNICO.md).

## Roteiro

| Fase | Entrega |
|---|---|
| 0 | Estrutura inicial dos repositórios e proteção contra segredos |
| 1 | Licença, aviso de terceiros e guias de contribuição e segurança |
| 2 | Esqueleto do backend e do frontend, CI e primeiro contato com a SEFAZ de homologação |
| 3 | Banco multiempresa com isolamento por empresa |
| 4 | Login com Google e modo homologação |
| 5 | Cadastro da empresa, certificado A1 e CSC |
| 6 | Tabelas fiscais de referência |
| 7 | Motor de cálculo do IBS, da CBS e do IS |
| 8 | Emissão de NFe |
| 9 | Emissão de NFCe com QR Code v3 |
| 10 | Cancelamento, carta de correção e inutilização |
| 11 | DANFE e DANFCe |
| 12 | Teste completo em homologação com IBS e CBS |
| 13 | Contingência |
| 14 | Notas recebidas e manifestação |
| 15 | Fonte fiscal paga opcional |
| 16 | Produção e observabilidade |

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
