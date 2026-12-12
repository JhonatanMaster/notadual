# Como contribuir com o NotaDual

Obrigado pelo interesse. Este guia explica como relatar problemas, propor mudanças e enviar código.
Antes de tudo, leia o [Código de Conduta](CODE_OF_CONDUCT.md) e a
[licença em português](LICENCA-EM-PORTUGUES.md).

## Antes de contribuir, entenda a licença

O NotaDual é **source-available** sob a [PolyForm Noncommercial License 1.0.0](LICENSE), e não open
source pela definição da OSI. Ao enviar uma contribuição (pull request, patch ou trecho de código numa
issue), você:

- concorda que ela seja distribuída sob a mesma licença do projeto;
- declara que escreveu o código ou que tem o direito de enviá-lo sob essa licença, e que ele não
  copia código de terceiros com licença incompatível nem código do seu empregador sem autorização.

Não pedimos a assinatura de um CLA (acordo formal de contribuição). A declaração acima, feita ao abrir
o pull request, é suficiente.

## Issues

- **Bug:** use o modelo "Relatar bug". Descreva o passo a passo, o resultado esperado e o obtido, e o
  cStat e a mensagem da SEFAZ, quando houver.
- **Funcionalidade:** use o modelo "Sugerir funcionalidade". Explique o problema antes da solução e
  cite a norma (NT, regra de validação) quando for exigência fiscal.
- **Vulnerabilidade de segurança:** **não abra issue pública.** Siga o [SECURITY.md](SECURITY.md).

**Nunca cole em issue, pull request ou comentário:** XML de nota real, CNPJ, CPF, chave de acesso,
inscrição estadual, nome ou endereço de cliente, certificado, senha, token ou conteúdo de `.env`. Se
precisar de um XML para reproduzir o problema, troque os dados por valores fictícios. Isso protege
você, seus clientes e o projeto (LGPD).

## Fluxo de trabalho

1. Faça um fork e crie uma branch a partir da `master` atualizada.
2. Instale os hooks do Git (uma vez por clone):

   ```bash
   scripts/instalar-hooks.sh
   ```

   O hook de pre commit roda o gitleaks no que está no stage e barra arquivos de configuração local,
   certificados, chaves e qualquer valor preenchido no `.env.example`. Ele precisa do gitleaks 8.19 ou
   mais novo instalado ou do Docker rodando. Não use `--no-verify`.
3. Faça a mudança com testes.
4. Abra o pull request preenchendo o modelo.

### Nome da branch

Formato `<tipo>/<assunto-em-kebab-case>`, sem acento:

| Prefixo | Quando usar | Exemplo |
|---|---|---|
| `feat/` | Nova funcionalidade | `feat/emissao-nfce-qrcode-v3` |
| `fix/` | Correção de bug ou ajuste de regra existente | `fix/arredondamento-total-ibs` |
| `update/` | Atualização de dependência, leiaute, schema ou configuração | `update/schemas-pl-010i` |

### Mensagem de commit

Seguimos uma variação do Conventional Commits, com o tipo entre colchetes:

```
[tipo](escopo): descricao curta no imperativo
```

- Tipos: `feat`, `fix`, `refactor`, `chore`, `docs`, `style`, `test`, `perf`, `ci`, `build`, `revert`.
- O escopo é opcional e indica o módulo ou a área (`motor`, `emissao`, `cofre`, `schemas`).
- Assunto com até cerca de 72 caracteres, sem ponto final.
- Um commit por mudança lógica. Não misture correção com funcionalidade nova.
- Mudança que quebra compatibilidade leva `!` depois do escopo e o rodapé `BREAKING CHANGE:`.

Exemplos:

```
[feat](motor): calcular credito presumido por cClassTrib
[fix](emissao): consultar a chave antes de reenviar nota incerta
[chore](schemas): incluir o pacote PL_010i
```

## O que nunca pode ser commitado

O `.gitignore`, o hook e o CI ajudam, mas a responsabilidade é de quem commita.

- Certificado digital e chaves (`*.pfx`, `*.p12`, `*.pem`, `*.key`, keystores).
- Arquivos `.env` com valores reais. Só o `.env.example`, com nomes de variáveis, entra no repositório.
- URL, usuário ou senha de banco, tokens de API, identificadores reais de projetos de infraestrutura.
- XML, PDF ou planilha com dados reais de empresas ou pessoas (CNPJ, CPF, chave de acesso).
- Configuração local de ferramentas de IA e editores.

Se você commitou um segredo por engano, siga a seção "Encontrei um segredo publicado" do
[SECURITY.md](SECURITY.md). Apagar o arquivo no commit seguinte não resolve, porque o histórico guarda.

## Testes são obrigatórios

- Toda correção traz um teste que falhava antes e passa depois.
- Toda regra fiscal nova traz testes com os cenários da norma, citando a NT ou a regra de validação.
- O cálculo de tributos (IBS, CBS, IS) é testado sem banco e sem rede.
- Os testes usam apenas dados fictícios. Para CNPJ e CPF, use números de teste válidos no dígito
  verificador, mas que não pertençam a ninguém.
- O pull request só é aceito com o CI verde.

## Banco de dados

Quando a mudança mexer no banco:

- crie uma migration nova em `supabase/migrations/` (nunca edite uma migration já publicada);
- a migration precisa ser idempotente, ou seja, rodar duas vezes seguidas sem erro;
- atualize o `supabase/schema.sql`.

## Documentação

- Atualize o `README.md` quando mudar o que o usuário vê ou o que já funciona.
- Atualize o [`docs/README-TECNICO.md`](docs/README-TECNICO.md) quando mudar arquitetura, fluxo ou
  gargalo conhecido.
- Decisão de arquitetura nova vira um ADR em [`docs/adr/`](docs/adr/), seguindo o
  [modelo](docs/adr/0000-modelo.md).
- Documentos em português do Brasil, com acentuação correta.

## Comentários no código

- Comente o porquê, não o quê.
- Em comentários, escreva em frases corridas e use "NFe" e "NFCe".
- Javadoc e JSDoc nas classes e funções públicas.
