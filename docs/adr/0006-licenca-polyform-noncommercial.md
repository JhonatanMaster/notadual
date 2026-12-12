# ADR 0006. Licença PolyForm Noncommercial 1.0.0

- **Situação:** aceita
- **Data:** 11/12/2026
- **Fase:** 1

## Contexto

O código do NotaDual fica visível no GitHub (ADR 0005). Código visível gera confiança num produto
fiscal, porque o cliente e o contador podem conferir como o IBS, a CBS e o IS são calculados. Ao mesmo
tempo, o NotaDual é um SaaS que será vendido. A licença precisa:

- permitir ler, estudar, testar e modificar o código;
- impedir que terceiros vendam o software ou o ofereçam como serviço pago;
- ser um texto pronto, conhecido e revisado por advogados, e não uma licença escrita do zero;
- ser compatível com as bibliotecas de terceiros que o projeto usa, todas sob MIT (ver `NOTICE`).

## Opções consideradas

1. **MIT ou Apache 2.0.** Open source pela OSI, simples e máxima adoção. Permitem uso comercial sem
   restrição: qualquer um pode hospedar o NotaDual e vender como serviço concorrente, sem pagar nada nem
   devolver melhorias. Não atendem ao objetivo comercial.
2. **AGPL 3.0.** Open source pela OSI. Obriga quem oferece o software por rede a publicar o código das
   modificações, o que desestimula concorrentes, mas **permite a venda**. Um concorrente pode cobrar
   pelo serviço desde que publique o código. Também afasta empresas que têm política contra AGPL.
3. **BUSL 1.1 (Business Source License).** Source-available. Permite uso não produtivo e o licenciante
   define um "uso adicional" permitido. Depois de uma data de mudança (até 4 anos), cada versão vira
   uma licença aberta (por exemplo Apache ou GPL). Boa para empresas que aceitam abrir versões antigas,
   mas exige escrever os parâmetros (uso adicional, data, licença de mudança), o que abre espaço para
   ambiguidade, e cria a obrigação futura de abrir o código.
4. **PolyForm Shield 1.0.0.** Source-available. Permite quase tudo, inclusive uso comercial, e proíbe só
   **concorrer** com o licenciante. Uma software house poderia usar o NotaDual internamente ou embutido
   em outro produto que não "concorra", e a fronteira do que é concorrência gera discussão.
5. **PolyForm Noncommercial 1.0.0.** Source-available. Permite qualquer finalidade não comercial: uso
   pessoal, estudo, pesquisa, hobby, e uso por instituições de ensino, organizações beneficentes, de
   pesquisa pública, de saúde, ambientais e de governo. Qualquer uso comercial exige licença à parte.
   Texto curto, em inglês simples, com cláusula de patente e prazo de 32 dias para corrigir violação.
6. **Commons Clause somada a uma licença aberta (por exemplo MIT com Commons Clause).** Proíbe "vender"
   o software. É um acréscimo a outra licença, e a combinação gera confusão: o nome da licença base
   (MIT, Apache) leva o leitor a achar que o projeto é aberto, e o termo "vender" é considerado vago.
   Caiu em desuso depois de polêmicas públicas.

## Decisão

Opção 5, **PolyForm Noncommercial License 1.0.0**, com o texto oficial integral e sem alteração no
arquivo `LICENSE` e a linha `Required Notice` com o copyright do autor no arquivo `NOTICE`.

Motivos principais:

- Bloqueia o uso comercial por terceiros de forma direta, sem depender de definir "concorrente" (Shield)
  nem de parâmetros escritos por nós (BUSL).
- Mantém o código visível e utilizável para estudo, escolas e órgãos públicos.
- O texto é padronizado, curto e mantido por um projeto conhecido, o que reduz o risco de interpretação.
- As bibliotecas MIT usadas pelo projeto permitem ser incorporadas a um software com outra licença,
  desde que o aviso de copyright e a licença MIT de cada uma sejam mantidos, o que o `NOTICE` faz.

O projeto se apresenta como **source-available**, e não open source, em todos os documentos públicos.
Um resumo não oficial em português fica em `LICENCA-EM-PORTUGUES.md`, sempre indicando que vale o texto
em inglês.

## Consequências

- **Contribuições externas tendem a ser menores.** Como a licença não é aprovada pela OSI, parte da
  comunidade não contribui com projetos source-available, e o projeto não entra em catálogos e
  programas que exigem licença aberta. Aceitamos esse custo em troca da proteção comercial.
- **Relicenciar no futuro exige direito sobre as contribuições.** O autor pode licenciar o próprio
  código como quiser, inclusive vender licenças comerciais. Já o código enviado por terceiros só pode
  ser relicenciado (por exemplo para uma licença comercial ou aberta) com autorização de cada
  contribuidor. Por isso o `CONTRIBUTING.md` pede a declaração de que o contribuidor tem direito sobre
  o código. Se o volume de contribuições crescer, reavaliar a adoção de um CLA formal antes de aceitar
  mudanças grandes.
- **Uso comercial pede licença à parte.** Empresas que quiserem usar o NotaDual (inclusive para emitir
  as próprias notas) precisam de licença comercial. O modelo e o contrato dessa licença ficam fora do
  repositório público.
- **Componentes MIT continuam MIT.** O `NOTICE` precisa ser atualizado sempre que uma dependência nova
  com exigência de aviso entrar no projeto.
- **Rever se o modelo de negócio mudar.** Se o projeto passar a buscar adoção ampla como open source,
  esta decisão deve ser substituída por um ADR novo, respeitando o direito dos contribuidores.
