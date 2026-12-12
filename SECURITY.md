# Política de segurança

O NotaDual guarda certificados digitais e emite documentos com valor fiscal. Uma falha de segurança aqui
pode causar prejuízo real a empresas e pessoas. Agradecemos quem encontra um problema e o informa de
forma responsável.

## Como reportar uma vulnerabilidade

**Não abra issue pública, pull request nem discussão sobre a vulnerabilidade.** Enquanto não houver
correção, divulgar o problema coloca em risco quem usa o sistema.

Use o **reporte privado de vulnerabilidades do GitHub** (Private vulnerability reporting):

1. Abra a aba **Security** do repositório.
2. Clique em **Report a vulnerability**.
3. Preencha o formulário. Só você e os mantenedores veem o conteúdo.

Mais detalhes na
[documentação do GitHub](https://docs.github.com/pt/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability).

Inclua, se possível:

- a versão ou o commit afetado;
- o passo a passo para reproduzir, com dados fictícios;
- o impacto que você imagina (o que um atacante conseguiria);
- uma sugestão de correção, se tiver.

Não envie certificado, senha, XML com dados reais nem dados de terceiros no reporte.

## Prazos pretendidos

O projeto é mantido por uma equipe pequena. Os prazos abaixo são o objetivo, não uma garantia.

| Etapa | Prazo pretendido |
|---|---|
| Confirmar o recebimento do reporte | até 3 dias úteis |
| Avaliação inicial e classificação da gravidade | até 10 dias úteis |
| Correção de falha crítica ou alta | até 30 dias depois da confirmação |
| Correção de falha média ou baixa | na próxima versão planejada |

Quando a correção sair, publicamos um Security Advisory no GitHub e, se você quiser, damos o crédito
pelo achado.

## Escopo

Estão no escopo, entre outros:

- **Vazamento de certificado digital ou CSC**: PFX, senha, chave de dados ou chave mestra expostos em
  log, resposta da API, mensagem de erro, arquivo temporário ou banco sem cifra.
- **Quebra do isolamento entre empresas**: um usuário da empresa A conseguir ler, alterar ou emitir
  dados da empresa B (falha de API ou de RLS).
- **Troca de ambiente produção e homologação**: conseguir emitir nota de produção a partir da
  homologação, ou o contrário, gravar dado de um ambiente no banco do outro, ou fazer o servidor
  aceitar o ambiente vindo só do navegador.
- **Injeção**: SQL, comando do sistema, cabeçalho, script (XSS) e injeção em templates.
- **XXE e ataques com XML**: entidade externa, DTD, "billion laughs" e assinatura XML que passa na
  validação sem cobrir o conteúdo.
- **Autenticação e autorização**: tomar a sessão de outro usuário, subir de papel, acessar rota sem
  login.
- **Duplicidade fiscal provocada**: forçar a emissão de duas notas para a mesma operação ou o consumo de
  números sem nota.
- **Segredos publicados** no repositório ou no histórico.

Fora do escopo:

- falhas nos serviços da SEFAZ, do Portal Nacional da NFe ou de outros terceiros (reporte a eles);
- negação de serviço por volume de requisições;
- engenharia social e ataques físicos;
- relatórios automáticos de ferramenta sem prova de impacto.

## Regras para testar

- **Nunca teste contra a SEFAZ de produção.** Use sempre o ambiente de homologação, com certificado e
  dados de teste.
- **Nunca use dados de terceiros.** Teste só com dados fictícios ou com contas e empresas que são suas.
- Não acesse, altere nem apague dados que não sejam seus. Se acessar dado de outra pessoa sem querer,
  pare, não guarde cópia e informe no reporte.
- Não faça testes que derrubem o serviço ou atrapalhem outros usuários.

Quem respeitar estas regras e reportar de forma privada não sofrerá nenhuma ação nossa por causa da
pesquisa.

## Encontrei um segredo publicado

Se você encontrar senha, token, certificado ou chave no repositório, em issue ou no histórico do Git:

1. **Não use o segredo** nem para testar se funciona.
2. Reporte pelo canal privado acima, indicando o arquivo, o commit ou o link, sem copiar o segredo.

O que os mantenedores fazem, nesta ordem:

1. **Trocar ou revogar a credencial na hora.** Tudo o que esteve num repositório público é considerado
   vazado, mesmo que por poucos minutos.
2. Conferir nos logs se a credencial foi usada.
3. Só depois limpar o histórico do Git. Limpar o histórico não desfaz cópias já feitas, por isso a troca
   vem primeiro.
4. Registrar o incidente e o que mudou para não se repetir.

Se o segredo for seu (você commitou por engano no seu fork), siga os mesmos passos: troque a credencial
primeiro.

## Versões com suporte

O projeto ainda está em desenvolvimento e não tem versão publicada. Até a primeira versão, só a branch
`master` recebe correções de segurança.
