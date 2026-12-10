#!/usr/bin/env bash
#
# Keep-alive de Supabase: hace una ESCRITURA real y minúscula a la BD para que el
# free tier NO pause el proyecto por inactividad. Lo corre el GitHub Action
# `.github/workflows/keepalive.yml` una vez al día.
#
# Por qué escribe (10-dic-2026): con un SELECT cada ~3 días el proyecto se pausó
# igual; Supabase cuenta la actividad de la base y la lectura no bastó. Ahora
# llama a la RPC public.latir() (migración 0049), que actualiza una fila.
#
# Reusa los secrets del release (SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY).
# NUNCA imprime la key (solo el código HTTP).
set -euo pipefail
: "${SUPABASE_URL:?falta SUPABASE_URL}"
: "${SUPABASE_SERVICE_ROLE_KEY:?falta SUPABASE_SERVICE_ROLE_KEY}"

code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
  "$SUPABASE_URL/rest/v1/rpc/latir" \
  -H "apikey: $SUPABASE_SERVICE_ROLE_KEY" \
  -H "Authorization: Bearer $SUPABASE_SERVICE_ROLE_KEY" \
  -H "Content-Type: application/json" \
  -d '{}')

echo "keep-alive HTTP $code"
# 2xx = OK. 402 (cuota excedida) también cuenta como actividad.
# Cualquier otro código (p. ej. 526 = proyecto ya pausado) falla el job para
# que GitHub mande el correo de aviso.
case "$code" in
  2*|402) echo "OK — proyecto activo"; exit 0 ;;
  *) echo "keep-alive: respuesta inesperada ($code)" >&2; exit 1 ;;
esac
