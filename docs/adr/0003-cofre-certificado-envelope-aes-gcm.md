# ADR 0003. Cofre de certificado com envelope AES-GCM

- **Situação:** aceita
- **Data:** 11/12/2026
- **Fase:** 0

## Contexto

Cada empresa envia seu certificado A1 (arquivo PFX e senha) e, na NFCe, pode ter um CSC. Quem tiver o
PFX e a senha assina notas em nome da empresa. Guardar a senha em texto puro ou o arquivo em disco
compartilhado não é aceitável num sistema multiempresa.

## Opções consideradas

1. **PFX em disco e senha em texto no banco.** Simples, mas um backup ou um acesso indevido ao banco
   expõe todos os certificados.
2. **Uma única chave fixa cifrando tudo.** Melhor que texto puro, mas rotacionar a chave exige
   recifrar tudo de uma vez, e um dado cifrado de uma empresa pode ser copiado para outra linha.
3. **KMS ou HSM gerenciado.** Mais seguro, mas com custo e dependência de provedor desproporcionais
   para o estágio atual.
4. **Envelope com AES-256-GCM.** Uma chave de dados aleatória por certificado (DEK), cifrada por uma
   chave mestra (KEK) que fica fora do banco e tem versão.

## Decisão

Opção 4.

- AES-256-GCM, IV de 12 bytes e tag de 128 bits.
- DEK aleatória por certificado, cifrada pela KEK do ambiente, com `kek_versao` gravada na linha.
- AAD com `tenant_id` e `certificado_id`, para que o dado cifrado não decifre fora da sua linha.
- PFX e senha decifrados só no worker, em cache curto por empresa, nunca em log nem na API.
- As tabelas `certificados` e `csc` não têm policy para usuários autenticados. Só o papel do backend
  lê essas tabelas.

## Consequências

- Vazamento do banco sozinho não expõe certificados.
- Rotação da KEK recifra só as DEKs, não os PFX.
- **Perder a KEK é perder todos os certificados.** Ela precisa de backup offline e procedimento de
  recuperação documentado fora deste repositório.
- A troca futura para KMS fica simples, porque só a origem da KEK muda.
