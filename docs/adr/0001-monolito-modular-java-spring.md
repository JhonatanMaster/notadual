# ADR 0001. Monólito modular em Java e Spring Boot

- **Situação:** aceita. A versão do Spring Boot (3) foi revista no [ADR 0007](0007-versao-spring-boot-e-isolamento-java-nfe.md), que adota a linha 4
- **Data:** 11/12/2026
- **Fase:** 0

## Contexto

Emitir NFe e NFCe exige assinatura XMLDSig com canonicalização (C14N), TLS mútuo com o certificado A1
de cada cliente, validação por XSD e um cálculo de IBS e CBS que precisa ser testado com precisão. O
time é pequeno e o produto ainda não tem carga que justifique operar vários serviços.

## Opções consideradas

1. **Microsserviços.** Escala por serviço, mas exige rede entre serviços, tracing distribuído,
   transação distribuída e mais custo de operação. Excessivo para o tamanho atual.
2. **Node.js com TypeScript.** Uma linguagem só com o frontend, mas as bibliotecas de XMLDSig, C14N e
   mTLS por cliente são menos maduras para NFe, e o ecossistema fiscal brasileiro em Java já resolve
   esses pontos.
3. **Monólito modular em Java 21 e Spring Boot 3.** Um deploy, módulos Maven com fronteiras claras,
   bibliotecas maduras para assinatura, mTLS e JAXB.

## Decisão

Opção 3. Um backend Java 21 com Spring Boot 3, dividido em módulos Maven (`app`, `identidade`,
`cadastro`, `credencial`, `referencia`, `motor-tributario`, `documento`, `sefaz-cliente`,
`transmissao`, `evento`, `impressao`).

## Consequências

- Deploy e depuração simples, uma transação de banco cobre documento e fila.
- O motor tributário fica puro e testável sem infraestrutura.
- A disciplina de fronteira entre módulos depende de revisão e de regras de dependência no Maven.
- A biblioteca java-nfe usa `javax.xml.bind` e precisa ficar isolada no módulo `sefaz-cliente` para
  conviver com o Jakarta do Spring Boot 3. Esse risco é validado na fase 2.
- Se um módulo precisar escalar sozinho (por exemplo o worker de transmissão), ele pode ser extraído
  depois, porque a fronteira já existe.
