## Resumo

<!-- O que muda e por quê. Cite a issue (Closes #123) e a norma, se houver (NT, regra de validação). -->

## Commits

<!-- Liste os commits no formato [tipo](escopo): descricao -->

-

## Como testar

<!-- Passo a passo para conferir a mudança, sempre com dados fictícios e no ambiente de homologação. -->

1.

## Checklist

- [ ] Não há segredo no código nem no histórico (certificado, senha, token, `.env`, URL de banco).
- [ ] Não há dado real (XML de nota real, CNPJ, CPF, chave de acesso, nome de cliente), nem nos testes.
- [ ] Os hooks estão instalados (`scripts/instalar-hooks.sh`) e o gitleaks passou.
- [ ] Testes novos ou alterados cobrem a mudança, e o CI está verde.
- [ ] `README.md` e `docs/README-TECNICO.md` atualizados, quando a mudança afeta o que eles descrevem.
- [ ] ADR criado em `docs/adr/`, se houve decisão de arquitetura.
- [ ] Se mexeu no banco: migration nova e idempotente (roda duas vezes sem erro) e `supabase/schema.sql` atualizado.
- [ ] Mensagens de commit no formato `[tipo](escopo): descricao` e branch no formato `tipo/assunto-em-kebab-case`.
- [ ] Declaro que tenho direito sobre este código e concordo que ele seja distribuído sob a licença do projeto (PolyForm Noncommercial 1.0.0).
