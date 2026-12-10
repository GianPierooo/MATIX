#!/usr/bin/env bash
#
# Corre un test SQL (supabase/tests/*.sql) contra la BD real sin dejar rastro.
# El test es un DO block que termina con `raise exception 'TESTS_OK'`: esa
# excepción revierte todo lo que creó. Pasa si la respuesta contiene el
# centinela; cualquier otro error (un assert) es un fallo.
#
#   uso:  bash tools/test-sql.sh supabase/tests/tareas_rpc_test.sql
set -uo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
SALIDA=$(bash "$AQUI/aplicar-migracion.sh" "$1" 2>&1)
if printf '%s' "$SALIDA" | grep -q 'TESTS_OK'; then
  echo "PASA — $1"
  exit 0
fi
echo "FALLA — $1"
printf '%s\n' "$SALIDA" | grep -v '^OK\|^HTTP'
exit 1
