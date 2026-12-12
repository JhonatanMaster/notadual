# ADR 0008. Deploy com Dokploy e Traefik, com ambientes de teste e produção

- **Situação:** aceita
- **Data:** 12/12/2026
- **Fase:** 2

## Contexto

O plano previa o backend na VPS com um Docker Compose próprio e o Caddy cuidando do HTTPS. A VPS de
destino já roda o Dokploy, que instala um Traefik ocupando as portas 80 e 443 e atende outras
aplicações. Um segundo proxy não consegue subir nas mesmas portas.

Também foi pedido um ambiente de teste separado do de produção, para validar uma versão nova antes de
ela chegar aos clientes. Isso é diferente do modo homologação do produto, que é um botão dentro do
painel e existe nos dois ambientes.

## Opções consideradas

1. **Manter o Caddy em outras portas, atrás do Traefik.** Dois proxies em série, dois lugares para
   errar o certificado e mais latência, sem ganho.
2. **Compose manual com labels do Traefik escritas à mão.** Funciona, mas o Dokploy não enxerga o
   serviço, e cada deploy vira comando manual na VPS.
3. **Serviço Docker Compose gerenciado pelo Dokploy.** O domínio e o HTTPS são cadastrados no painel,
   que gera as labels, e o deploy sai a cada push na branch configurada.

## Decisão

Opção 3. O arquivo `deploy/docker-compose.yml` fica no repositório público, porque é genérico. Ele não
tem domínio, IP, porta publicada nem segredo, e serve de receita para quem quiser estudar o projeto. O
roteiro real da VPS, com domínios e passos de operação, continua no repositório privado
([ADR 0005](0005-repositorio-publico-e-privado.md)).

São dois serviços no Dokploy, a partir do mesmo arquivo.

| | Produção | Teste |
|---|---|---|
| Branch | `master` | branch da fase em validação |
| Banco | Supabase de produção e, no modo homologação, o de homologação | Só o Supabase de homologação |
| SEFAZ | Produção e, no modo homologação, homologação | Só homologação |
| Memória | Limite maior | Limite menor |

## Consequências

- O HTTPS e a renovação do certificado ficam com o Traefik, que já atende as outras aplicações.
- O backend fica na rede `dokploy-network`, compartilhada com as outras aplicações da VPS, que
  alcançam a porta 8080 sem passar pelo proxy. Por isso nenhuma rota pode confiar na origem de rede:
  toda rota da API exige o token do usuário, e limites de uso futuros contam por empresa e usuário, não
  por IP, já que o cabeçalho `X-Forwarded-For` pode ser forjado por quem está na mesma rede.
- O ambiente de teste nunca pode falar com a SEFAZ de produção nem com o banco de produção. Isso passa
  a ser garantido por configuração e por teste a partir da fase 4.
- Duas JVMs na mesma VPS disputam memória com as outras aplicações. Os limites ficam por variável.
