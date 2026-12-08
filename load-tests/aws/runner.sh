#!/bin/bash
# Se ejecuta en la máquina de carga de AWS (infra/loadtest.tf), por Session Manager, desde la carpeta load-tests
# copiada a la máquina. Ver la sección «En AWS» de load-tests/README.md.
#
#   runner.sh crear-base                  crea mikuna_load_db en el RDS (si no existe)
#   runner.sh sembrar <clientes>          carga seed/seed.sql en mikuna_load_db con ese número de clientes
#   runner.sh k6 <script.js> [VAR=valor]  corre k6 y sube los informes a s3://$BUCKET/load-tests/reports/
set -euo pipefail
cd "$(dirname "$0")/.."

region="${AWS_REGION:-us-east-1}"
infra_env="$(aws ssm get-parameter --region "$region" --name /mikuna/infra-env --with-decryption \
  --query Parameter.Value --output text)"
value() { printf '%s\n' "$infra_env" | sed -n "s/^$1=//p"; }

# Credenciales de la base sacadas de la misma configuración que usa el backend.
PGHOST="$(value DB_URL | sed -E 's#^jdbc:postgresql://([^:/]+).*#\1#')"
PGUSER="$(value DB_USERNAME)"
PGPASSWORD="$(value DB_PASSWORD)"
export PGHOST PGUSER PGPASSWORD PGSSLMODE=require

case "${1:-}" in
  crear-base)
    if [ "$(psql -d mikuna_db -tAc "SELECT 1 FROM pg_database WHERE datname = 'mikuna_load_db'")" = 1 ]; then
      echo "mikuna_load_db ya existe."
    else
      psql -d mikuna_db -c 'CREATE DATABASE mikuna_load_db'
    fi
    ;;
  sembrar)
    psql -d mikuna_load_db -v clientes="${2:-300}" -f seed/seed.sql
    ;;
  k6)
    script="$2"
    shift 2
    : "${BUCKET:?Falta BUCKET (bucket de artefactos)}"
    ulimit -n 65535
    mkdir -p reports
    touch /tmp/inicio-k6
    status=0
    env "$@" k6 run --quiet "$script" || status=$?
    # Los informes se suben aunque se incumplan los umbrales (k6 sale con 99): son el resultado.
    find reports -type f -newer /tmp/inicio-k6 | while read -r report; do
      aws s3 cp "$report" "s3://$BUCKET/load-tests/$report" --only-show-errors
      echo "Informe: $report"
    done
    exit "$status"
    ;;
  *)
    echo "Uso: runner.sh crear-base | sembrar <clientes> | k6 <script.js> [VAR=valor ...]" >&2
    exit 2
    ;;
esac
