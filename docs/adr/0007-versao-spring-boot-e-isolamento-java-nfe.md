# ADR 0007. Versão do Spring Boot e isolamento da java-nfe

- **Situação:** aceita
- **Data:** 11/12/2026
- **Fase:** 2

## Contexto

O ADR 0001 previa Spring Boot 3. Na data desta decisão, o Maven Central tinha:

- **Spring Boot 4.2.0** (publicado em 19/11/2026), última versão estável, com a 4.1.3 na linha anterior;
- **Spring Boot 3.5.16**, última da linha 3. A 3.5 é a última versão da geração 3 e tem janela de
  suporte gratuito menor que a da linha 4 (datas oficiais em `spring.io/projects/spring-boot#support`).

A biblioteca de comunicação com a SEFAZ, **java-nfe 4.3.1** (MIT, no Maven Central), foi feita para
Java 8 e usa:

- o JAXB antigo, no pacote `javax.xml.bind` (`com.sun.xml.bind:jaxb-impl` 2.3.1 e `jaxb-core`
  2.3.0.1), que saiu do JDK no Java 11;
- o Apache Axis2 1.7.5 com `commons-httpclient` 3.1 para os webservices SOAP;
- a java-certificado 3.17 para abrir o PFX e montar o TLS mútuo.

O Spring Boot 3 e o 4 usam Jakarta EE (`jakarta.*`). A dúvida era se as duas linhas de JAXB convivem
no mesmo classpath e se a java-nfe roda no Java 21 sem ajustes.

## Opções consideradas

1. **Spring Boot 4.2 (linha 4).** Versão atual, maior janela de suporte, Jackson 3 e módulos menores.
   Risco: mudanças grandes em relação ao Boot 3 (pacotes de teste, nomes de starters).
2. **Spring Boot 3.5.** Mais conhecido, mas já perto do fim do suporte gratuito, o que obrigaria uma
   migração para a linha 4 logo no começo do produto.
3. **Reescrever a camada SOAP e de assinatura sem a java-nfe.** Elimina as dependências antigas, mas
   atrasa o projeto e troca um código testado em produção por outro novo, num ponto crítico.

## Decisão

Opção 1, **Spring Boot 4.2.0** com **Java 21**, e a java-nfe isolada no módulo `sefaz-cliente`.

A convivência foi provada na fase 2 por testes automatizados, sem acessar a SEFAZ:

- os pacotes `javax.xml.bind` e `jakarta.xml.bind` são diferentes, então as duas implementações de
  JAXB carregam lado a lado. O Boot 4.2 gerencia apenas o JAXB Jakarta (`org.glassfish.jaxb` 4.x) e não
  promove o `com.sun.xml.bind:jaxb-impl`. Mesmo assim, o POM pai fixa `jaxb-api`, `jaxb-impl`,
  `jaxb-core` e `jaxb-xjc` na linha 2.3 para que nenhuma atualização de BOM troque por uma versão
  Jakarta sem ninguém perceber;
- a `javax.xml.bind:jaxb-api` 2.3.1 é declarada no `sefaz-cliente`, porque a java-nfe usa a API sem
  declará-la;
- o `xalan` 2.7.0, que vem pelo `axis2-jaxws`, foi excluído. Ele tem vulnerabilidades conhecidas e se
  registra como `TransformerFactory` padrão da JVM. Os testes provam a assinatura, a montagem da chamada
  de status e o stub do Axis2 sem ele;
- a assinatura XMLDSig da java-nfe (enveloped, C14N inclusiva, RSA SHA1) funciona no Java 21 e o XML
  assinado passa no XSD oficial do PL_010h.

Regras de isolamento:

- só o `sefaz-cliente` declara a java-nfe. O módulo expõe tipos próprios (`CertificadoA1`,
  `StatusSefaz`, `ServicoStatusSefaz`, `AmbienteSefaz`) e converte as exceções da biblioteca em
  `SefazClienteException`;
- o `app` não importa nada de `br.com.swconsultoria`. Isso é garantido no build pelo teste de
  arquitetura `IsolamentoJavaNfeTest` (ArchUnit 1.5.1, `archunit-junit5` em escopo de teste), que
  proíbe dependência das classes de produção do `app` com `br.com.swconsultoria..` e `br.com.samuel..`.
  O ArchUnit foi escolhido no lugar do `maven-dependency-plugin:analyze-only` com `failOnWarning`
  porque a análise de dependências olha o POM, não o uso de classes: a java-nfe chega ao `app` de
  forma transitiva pelo `sefaz-cliente` e o plugin não acusaria um `import` direto, além de gerar
  avisos falsos com os starters do Spring Boot. O ArchUnit lê o bytecode do Java 21 sem ajuste;
- a trava de produção tem duas camadas. A `ConfiguracaoSefazFactory` recusa montar configuração fora de
  homologação e seus métodos `criar` só são visíveis dentro do pacote `br.com.notadual.sefaz`. Como o
  `ConfiguracoesNfe` da java-nfe é mutável, cada serviço confere de novo o ambiente imediatamente antes
  da chamada de rede e recusa o retorno da SEFAZ cujo `tpAmb` não seja 2;
- o certificado é aberto em modo multithreading, para a biblioteca não registrar o certificado como
  protocolo HTTPS global da JVM.

## Consequências

- O produto começa na linha de suporte mais longa e não precisa migrar de geração logo depois.
- O código usa os nomes da linha 4: `spring-boot-starter-webmvc`, `spring-boot-starter-webmvc-test` e
  `org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc`.
- O health do Actuator no Boot 4 liga os grupos liveness e readiness por padrão e os lista na resposta.
  Eles foram desligados para o health devolver só o status.
- A java-nfe traz dependências antigas (Axis2 1.7.5, `commons-httpclient` 3.1, `commons-io` 2.1,
  Woodstox 4.2). Elas ficam confinadas ao `sefaz-cliente`, mas precisam de acompanhamento por análise
  de dependências no CI (pendência) e de avaliação de troca da camada SOAP no futuro.
- A classe `Assinar` da java-nfe guarda chave privada e `KeyInfo` em campos estáticos. Duas assinaturas
  simultâneas de empresas diferentes podem trocar a chave. **Antes da emissão (fase 8), a assinatura
  precisa ser serializada ou reescrita no `sefaz-cliente`.**
- O Java 21 recusa RSA SHA1 na validação segura de XMLDSig. A assinatura não é afetada, mas conferir
  assinatura de retorno da SEFAZ vai exigir desligar a validação segura só naquele contexto.
- A java-nfe e a java-certificado registram em INFO o XML enviado e o CNPJ do certificado. O
  `application.yml` corta esses pacotes em WARN, e um teste garante isso.
- Existe a java-nfe 4.3.3 no Maven Central. A fase 2 usa a 4.3.1 do plano. A atualização fica para
  quando a emissão começar, com os mesmos testes servindo de rede de proteção.
- **Atualização de 12/12/2026.** A java-nfe passou para a 4.3.3, que traz as classes dos eventos novos
  da reforma (211122, 211134, 412150 e 412154) e os grupos `TEstornoCredNFe` e
  `TIdentificacaoAdicional`. A mesma versão trocou a impressão Jasper por HTML e PDF e passou a trazer
  em escopo compile Thymeleaf, OGNL, OpenHTMLtoPDF, PDFBox 2.0.24 e ZXing 3.2.1. Essas bibliotecas
  foram excluídas no `sefaz-cliente`, porque o NotaDual faz a impressão própria na fase 11, e o teste
  `ImpressaoJavaNfeForaDeUsoTest` impede o uso do pacote de impressão da biblioteca. Os testes de
  assinatura, XSD, XXE e status continuaram passando sem mudança.
