# ADR 0005. Repositório público e repositório privado

- **Situação:** aceita
- **Data:** 11/12/2026
- **Fase:** 0

## Contexto

O código do NotaDual fica visível no GitHub (source-available). Ao mesmo tempo existem materiais que
não podem ser públicos: planejamento, infraestrutura e deploy, configuração real dos bancos, runbooks,
PDFs de normas técnicas, manuais e contratos de fornecedores, material comercial e documentos de teste
com dados reais.

## Opções consideradas

1. **Um repositório público, com pastas ignoradas.** Depende só do `.gitignore`. Um erro de digitação
   ou um `git add` amplo publica o que não devia, e o histórico do Git guarda para sempre.
2. **Um repositório privado só.** Seguro, mas perde a vitrine do código e a confiança que ele gera.
3. **Dois repositórios: um público e um privado.** O que é sensível nem existe na árvore do público.

## Decisão

Opção 3.

- **Público (`notadual`):** código, migrations, `schema.sql`, XSD oficiais, seeds de tabelas públicas,
  READMEs, ADRs, licença e guias, `.env.example` só com nomes de variáveis.
- **Privado:** planejamento, material de ensino interno, changelog interno, PDFs de normas, infra e
  deploy, runbooks, configuração real, documentos de teste com dados reais, material de fornecedores
  e comercial.

O público tem defesa em camadas: `.gitignore`, hook de pre commit com gitleaks e bloqueio de arquivos
de configuração local, e gitleaks no CI.

## Consequências

- Um vazamento exige falhar em várias camadas ao mesmo tempo.
- Mudanças que tocam os dois lados (por exemplo um deploy novo) viram duas alterações, uma em cada
  repositório.
- A documentação pública não pode citar caminhos de máquina, identificadores de projeto nem dados
  internos.
