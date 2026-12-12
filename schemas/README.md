# Schemas oficiais da NFe e da NFCe

Os XSD oficiais ficam versionados **uma pasta por pacote de liberação (PL)**. Quando a SEFAZ publicar um
PL novo, ele entra numa pasta nova (por exemplo `PL_010i/`), sem sobrescrever a anterior. A troca do PL
usado pelo sistema é uma mudança explícita no código, revisada e testada.

## Índice

| Pasta | Pacote | Versão | Origem | Data da cópia | Arquivos |
|---|---|---|---|---|---|
| [`PL_010h/`](PL_010h/) | PL_010h (NFe e NFCe 4.00, com os grupos da Reforma Tributária e os eventos) | v1.03 | [Portal Nacional da NFe](https://www.nfe.fazenda.gov.br/portal/) | 11/12/2026 | 128 XSD e o `schemas.lst` |

## PL_010h

- Conferido contra o pacote oficial `PL_010h_v1.03`: os 9 arquivos do pacote (`leiauteNFe_v4.00.xsd`,
  `nfe_v4.00.xsd`, `tiposBasico_v4.00.xsd`, `DFeTiposBasicos_v1.00.xsd`, `xmldsig-core-schema_v1.01.xsd`,
  `tiposBasico_v1.03.xsd`, `e110001_v1.00.xsd`, `e110300_v1.00.xsd` e `e412140_v1.00.xsd`) têm o mesmo
  conteúdo da versão oficial, com diferença apenas de fim de linha.
- Os demais XSD (consultas, eventos e retornos) vêm de pacotes anteriores e continuam válidos no PL_010h,
  pois o pacote oficial só traz os arquivos que mudaram.
- O arquivo `e112120_v1.00.xsd` foi distribuído com um espaço antes da extensão (`e112120_v1.00 .xsd`).
  Nenhum XSD importa esse arquivo pelo nome, então ele foi copiado com o nome corrigido, e a linha do
  `schemas.lst` foi ajustada.
- O `schemas.lst` lista todos os XSD da pasta, um por linha. Os arquivos `e110300_v1.00.xsd` e
  `e412140_v1.00.xsd`, que chegaram no PL_010h, foram incluídos na lista.

## Regras

1. Cada PL novo vira uma pasta nova com o nome do pacote (`PL_010i/`, `PL_011a/` e assim por diante).
2. Os arquivos são copiados como foram publicados. A única exceção aceita é corrigir nome de arquivo
   inválido, registrada nesta página.
3. Toda pasta nova ganha uma linha no índice acima, com versão, origem, data da cópia e quantidade.
4. Os PDFs das notas técnicas **não** ficam aqui. Aqui ficam só os XSD e os links oficiais.
