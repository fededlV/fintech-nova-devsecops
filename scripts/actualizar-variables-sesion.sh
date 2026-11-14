#!/usr/bin/env bash
# Update the per-session AWS variables in GitLab (docs/ESPECIFICACION.md
# Part V.2.B step 4 and Part V.3.A).
#
# Usage: ./scripts/actualizar-variables-sesion.sh <NUEVA_EC2_IP> <RUTA_VOCKEY_PEM>
#
# Sets, with environment_scope=production, Protected and not Masked:
#   - EC2_IP          (variable_type=env_var) = <NUEVA_EC2_IP>
#   - SSH_PRIVATE_KEY (variable_type=file)    = content of <RUTA_VOCKEY_PEM>
# Each variable is updated with PUT .../variables/:key?filter[environment_scope]=production;
# if GitLab answers 404 it is created with POST. EC2_IP is read back afterwards.
#
# Environment:
#   GITLAB_API_TOKEN   required; token with scope api (Maintainer). Never commit it.
#   GITLAB_API_URL     default https://labsys.frc.utn.edu.ar/gitlab/api/v4
#   GITLAB_PROJECT_ID  default 24777 (grupo-16/tp2026-grupo16)
#
# Exit codes: 0 ok, 1 API or verification failure, 2 invalid arguments or environment.
# The token travels in a header file, never in the curl command line.
set -euo pipefail

SCOPE="production"
API="${GITLAB_API_URL:-https://labsys.frc.utn.edu.ar/gitlab/api/v4}"
API="${API%/}"
PROJECT="${GITLAB_PROJECT_ID:-24777}"
FILTER="filter%5Benvironment_scope%5D=$SCOPE"

usage() {
  echo "Uso: $0 <NUEVA_EC2_IP> <RUTA_VOCKEY_PEM>" >&2
  echo "Requiere la variable de entorno GITLAB_API_TOKEN (token con scope api)." >&2
  exit 2
}

fail_arg() {
  echo "ERROR: $1" >&2
  exit 2
}

is_ipv4() {
  local IFS=. octet
  local -a parts
  [[ "$1" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || return 1
  read -r -a parts <<< "$1"
  for octet in "${parts[@]}"; do
    (( 10#$octet <= 255 )) || return 1
  done
}

[[ $# -eq 2 ]] || usage
IP="$1"
PEM="$2"
is_ipv4 "$IP" || fail_arg "'$IP' no es una dirección IPv4 válida."
[[ -f "$PEM" && -r "$PEM" ]] || fail_arg "no se puede leer el archivo de clave '$PEM'."
grep -q -- '-----BEGIN [A-Z ]*PRIVATE KEY-----' "$PEM" \
  || fail_arg "'$PEM' no contiene una clave privada PEM."
[[ -n "${GITLAB_API_TOKEN:-}" ]] || fail_arg "GITLAB_API_TOKEN no está definida."

WORK="$(umask 077 && mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
printf 'PRIVATE-TOKEN: %s\n' "$GITLAB_API_TOKEN" > "$WORK/headers"

# api <method> <url> [curl data args...]: prints the HTTP status, body in $WORK/body.
api() {
  local method="$1" url="$2"
  shift 2
  curl -sS -g -o "$WORK/body" -w '%{http_code}' --connect-timeout 10 --max-time 30 \
    -H @"$WORK/headers" -X "$method" "$url" "$@" \
    || { echo "ERROR: no se pudo conectar con $API." >&2; return 1; }
}

status_text() {
  case "$1" in
    200) echo "HTTP 200 OK" ;;
    201) echo "HTTP 201 Created" ;;
    *) echo "HTTP $1" ;;
  esac
}

# api_error <key> <code>: GitLab error bodies carry only a message, never the value.
api_error() {
  echo "ERROR: $1 ($SCOPE): $(status_text "$2"): $(head -c 300 "$WORK/body")" >&2
  exit 1
}

# set_var <key> <variable_type> <curl --data-urlencode value arg>
set_var() {
  local key="$1" type="$2" value_arg="$3" code
  local -a fields=(--data-urlencode "$value_arg" --data "variable_type=$type"
    --data "protected=true" --data "masked=false" --data "environment_scope=$SCOPE")
  code="$(api PUT "$API/projects/$PROJECT/variables/$key?$FILTER" "${fields[@]}")" || exit 1
  if [[ "$code" == "404" ]]; then
    code="$(api POST "$API/projects/$PROJECT/variables" --data "key=$key" "${fields[@]}")" || exit 1
  fi
  [[ "$code" == "200" || "$code" == "201" ]] || api_error "$key" "$code"
  echo "$key ($SCOPE): $(status_text "$code")"
}

set_var EC2_IP env_var "value=$IP"
set_var SSH_PRIVATE_KEY file "value@$PEM"

code="$(api GET "$API/projects/$PROJECT/variables/EC2_IP?$FILTER")" || exit 1
[[ "$code" == "200" ]] || api_error EC2_IP "$code"
stored="$(grep -o '"value": *"[^"]*"' "$WORK/body" | head -1 | sed 's/.*"\([^"]*\)"$/\1/')"
if [[ "$stored" != "$IP" ]]; then
  echo "ERROR: EC2_IP ($SCOPE) quedó con '$stored' en lugar de '$IP'." >&2
  exit 1
fi
echo "Verificado: EC2_IP ($SCOPE) = $IP"
