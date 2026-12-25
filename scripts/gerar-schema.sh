#!/usr/bin/env bash
# Gera o supabase/schema.sql a partir das migrations num Postgres descartavel e roda os testes do banco,
# inclusive a prova de sensibilidade, que precisa terminar com o erro esperado.
# As migrations sao aplicadas duas vezes e os dumps das duas rodadas comparados, como prova de
# idempotencia. O container e removido no fim, mesmo em caso de erro.
# Requisito unico e o Docker. Usado igual na maquina local e no CI.

set -euo pipefail

raiz="$(git rev-parse --show-toplevel)"
cd "$raiz"

# Ordem dos arquivos pelo glob nao pode depender do idioma da maquina
export LC_ALL=C

# Mesma versao do Postgres do Supabase de homologacao, conferida pelo MCP em 25/12/2026. O digest
# impede que uma imagem nova publicada com a mesma tag mude o schema.sql sem mudanca nas migrations.
# Ao atualizar, trocar tag e digest juntos e conferir a versao da homologacao de novo.
imagem="postgres:17.12@sha256:00bac32e99d4924150fa2a55aa5ae7ef0cea493b04f9484af55219ca20152a57"
container="notadual-schema-$$-$RANDOM"

limpar() {
  docker rm -f "$container" >/dev/null 2>&1 || true
}
trap limpar EXIT

# Autenticacao trust porque o banco so existe dentro do container, sem porta publicada e sem senha real
docker run -d --name "$container" -e POSTGRES_HOST_AUTH_METHOD=trust "$imagem" >/dev/null

# O entrypoint da imagem sobe um servidor temporario so no socket para a inicializacao. Esperar pelo
# TCP garante que ja e o servidor definitivo
pronto=0
for _ in $(seq 1 60); do
  if docker exec "$container" pg_isready -q -h 127.0.0.1 -U postgres; then
    pronto=1
    break
  fi
  sleep 1
done
if [ "$pronto" -ne 1 ]; then
  echo "O Postgres do container nao ficou pronto a tempo." >&2
  docker logs "$container" >&2 || true
  exit 1
fi

# Cada arquivo numa transacao propria, como o MCP aplica uma migration
aplicar() {
  echo "Aplicando $1"
  docker exec -i "$container" psql -X -q -h 127.0.0.1 -U postgres -d postgres \
    -v ON_ERROR_STOP=1 --single-transaction < "$1"
}

# As linhas de versao mudam a cada versao menor da imagem e o restrict traz uma chave aleatoria por
# execucao. Tirar as duas deixa o arquivo estavel entre maquinas e execucoes
dump_schema() {
  docker exec "$container" pg_dump -h 127.0.0.1 -U postgres -d postgres \
    --schema-only --schema=public --schema=app --schema=plataforma --no-owner \
    | sed -e '/^\\restrict /d' -e '/^\\unrestrict /d' \
          -e '/^-- Dumped from database version/d' -e '/^-- Dumped by pg_dump version/d'
}

aplicar supabase/tests/0000_stub_supabase_ci.sql

for f in supabase/migrations/*.sql; do
  aplicar "$f"
done
primeira="$(dump_schema)"

for f in supabase/migrations/*.sql; do
  aplicar "$f"
done
segunda="$(dump_schema)"

if [ "$primeira" != "$segunda" ]; then
  echo "As migrations nao sao idempotentes. O schema mudou na segunda aplicacao." >&2
  diff <(printf '%s\n' "$primeira") <(printf '%s\n' "$segunda") >&2 || true
  exit 1
fi

aplicar supabase/tests/0001_guarda_rls.sql
aplicar supabase/tests/0002_isolamento_tenants.sql
aplicar supabase/tests/0004_guarda_papeis.sql
aplicar supabase/tests/0005_plataforma_encerramento.sql
aplicar supabase/tests/0006_auditoria_repeatable_read.sql
aplicar supabase/tests/0007_dono_sem_bypassrls.sql

# O 0003 sempre termina com erro, de proposito, para desfazer o que criou. O que importa e o texto do
# erro. So SENSIBILIDADE OK prova que a contagem do 0002 enxerga uma leitura cruzada. Qualquer outro
# erro, ou nenhum erro, falha o script
if saida="$(aplicar supabase/tests/0003_sensibilidade.sql 2>&1)"; then
  printf '%s\n' "$saida" >&2
  echo "O teste de sensibilidade terminou sem erro, e deveria terminar com SENSIBILIDADE OK." >&2
  exit 1
fi
if ! grep -q 'SENSIBILIDADE OK' <<<"$saida"; then
  printf '%s\n' "$saida" >&2
  echo "O teste de sensibilidade nao detectou a leitura cruzada." >&2
  exit 1
fi
echo "Sensibilidade detectada (0003 terminou com SENSIBILIDADE OK, como esperado)"

printf '%s\n' "$segunda" > supabase/schema.sql
echo "supabase/schema.sql gerado"
