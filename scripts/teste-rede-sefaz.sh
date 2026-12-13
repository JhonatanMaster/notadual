#!/usr/bin/env bash
# Teste de rede da VPS com a SEFAZ, sem certificado. Leva cerca de 5 minutos.
#
# Rodar na VPS. O script faz duas conferencias.
#   1. Mostra so o pais do IP publico. O esperado e BR, pois algumas SEFAZ
#      bloqueiam IP de fora do Brasil. Pede apenas o pais para nao trazer IP,
#      cidade nem provedor para a tela.
#   2. Tenta alcancar os webservices de homologacao. Sem certificado a SEFAZ
#      nao atende a chamada, mas a forma como ela recusa mostra se a rede chega la.
#
# Como ler o rc de cada linha (codigo de saida do curl)
#   rc=0 com http 200, 400, 403 ou 500
#       Alcancavel. A SEFAZ respondeu e so pediu o certificado.
#   rc=35, rc=56 ou rc=58
#       Alcancavel. O TLS abriu e parou porque a SEFAZ exige certificado de cliente.
#   rc=60
#       Alcancavel. A conexao abriu, mas o servidor usa certificado da ICP Brasil,
#       que nao vem na lista de autoridades do Linux. O backend nao depende dessa
#       lista, pois a java-nfe confere a SEFAZ com a cadeia ICP Brasil propria.
#   rc=28 (timeout) ou rc=7 (conexao recusada)
#       Problema. Repetir em outro horario e conferir o status no portal da SEFAZ.
#       Se so a VPS falhar e outro computador conseguir, e bloqueio de IP. Pedir
#       liberacao a SEFAZ ou trocar de hospedagem.
#   rc=6
#       Falha de DNS na VPS. Ajustar o resolvedor, por exemplo 1.1.1.1 ou 8.8.8.8.
#
# Nao publicar a saida deste script em issue, chat ou commit. Ela mostra a latencia
# e o resultado de cada SEFAZ a partir do servidor, o que ajuda quem quer mapear a
# infraestrutura. Guardar so no notaduallogs.md do repositorio privado.
#
# Todo curl aceita so o protocolo https, para nunca cair em HTTP sem TLS.
#
# Nunca fixar IP dos webservices. A SVRS pede para resolver sempre pelo DNS.
#
# A etapa 2, com certificado e cStat 107, e feita pelo backend na fase 2.

set -u

echo "== 1. Pais do IP publico (esperado BR)"
curl -s --proto '=https' https://ipinfo.io/country
echo
echo

echo "== 2. Webservices de homologacao"
for url in \
  https://homologacao.nfe.fazenda.sp.gov.br/ws/nfestatusservico4.asmx \
  https://nfe-homologacao.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx \
  https://hom.sefazvirtual.fazenda.gov.br/NFeStatusServico4/NFeStatusServico4.asmx \
  https://hnfe.fazenda.mg.gov.br/nfe2/services/NFeStatusServico4 \
  https://homologacao.nfe.sefa.pr.gov.br/nfe/NFeStatusServico4 \
  https://hnfe.sefaz.ba.gov.br/webservices/NFeStatusServico4/NFeStatusServico4.asmx \
  https://hom1.nfe.fazenda.gov.br/NFeDistribuicaoDFe/NFeDistribuicaoDFe.asmx
do
  r=$(curl -s --proto '=https' -o /dev/null -w "http=%{http_code} conexao=%{time_connect}s" --connect-timeout 10 -m 20 "$url"); rc=$?
  case $rc in
    0|35|56|58|60) situacao="ALCANCADA" ;;
    6) situacao="FALHA DNS" ;;
    *) situacao="FALHA REDE" ;;
  esac
  echo "$situacao rc=$rc $r  $url"
done
