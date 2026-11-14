#!/usr/bin/env bash
# check() evaluates its condition later, so single quotes are intentional.
# shellcheck disable=SC2016
# Test for scripts/actualizar-variables-sesion.sh.
# Runs the script against a local mock of the GitLab project variables API
# (python3 http.server on 127.0.0.1), so no real GitLab variable is touched.
set -euo pipefail

REPO="$(git rev-parse --show-toplevel)"
SCRIPT="$REPO/scripts/actualizar-variables-sesion.sh"
WORK="$(mktemp -d)"
MOCK_PID=""
failures=0

cleanup() {
  if [[ -n "$MOCK_PID" ]]; then kill "$MOCK_PID" 2>/dev/null || true; fi
  rm -rf "$WORK"
}
trap cleanup EXIT

TOKEN="glpat-test-token-123"
IP="54.210.10.20"
PEM="$WORK/labsuser.pem"
# Fake key: the PEM armor is assembled at runtime so the source never holds a
# literal private key block (it would trip the secret-detection gate).
KIND="RSA PRIVATE KEY"
printf -- "-----%s %s-----\n%s\n%s\n-----%s %s-----\n" BEGIN "$KIND" \
  'MIIEowIBAAKCAQEAfakekeymaterial+/=' 'c2Vjb25kbGluZQ==' END "$KIND" > "$PEM"

# Mock of /api/v4/projects/:id/variables. State is a JSON list of variables;
# every request is appended to requests.jsonl.
cat > "$WORK/mock.py" <<'EOF'
import json, os, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlsplit, parse_qs

STATE, LOG, MODE, TOKEN = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
BASE = "/gitlab/api/v4/projects/24777/variables"

def load():
    with open(STATE) as f:
        return json.load(f)

def save(v):
    with open(STATE, "w") as f:
        json.dump(v, f)

class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def handle_any(self, method):
        u = urlsplit(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        n = int(self.headers.get("Content-Length") or 0)
        form = {k: v[0] for k, v in parse_qs(self.rfile.read(n).decode(), keep_blank_values=True).items()}
        with open(LOG, "a") as f:
            f.write(json.dumps({"method": method, "path": u.path, "query": q, "form": form,
                                "token": self.headers.get("PRIVATE-TOKEN")}) + "\n")
        if self.headers.get("PRIVATE-TOKEN") != TOKEN or MODE == "unauthorized":
            return self.reply(401, {"message": "401 Unauthorized"})
        vs = load()
        scope = q.get("filter[environment_scope]")
        def find(key):
            for v in vs:
                if v["key"] == key and v["environment_scope"] == scope:
                    return v
        if method == "POST" and u.path == BASE:
            new = {"key": form["key"], "value": form["value"],
                   "variable_type": form.get("variable_type", "env_var"),
                   "protected": form.get("protected") == "true",
                   "masked": form.get("masked") == "true",
                   "environment_scope": form.get("environment_scope", "*")}
            vs.append(new)
            save(vs)
            return self.reply(201, new)
        if not u.path.startswith(BASE + "/") or scope is None:
            return self.reply(400, {"message": "bad request"})
        v = find(u.path[len(BASE) + 1:])
        if v is None:
            return self.reply(404, {"message": "404 Variable Not Found"})
        if method == "GET":
            out = dict(v)
            if MODE == "stale_get" and out["key"] == "EC2_IP":
                out["value"] = "1.1.1.1"
            return self.reply(200, out)
        for k in ("value", "variable_type", "environment_scope"):
            if k in form:
                v[k] = form[k]
        for k in ("protected", "masked"):
            if k in form:
                v[k] = form[k] == "true"
        save(vs)
        return self.reply(200, v)

    def do_GET(self):
        self.handle_any("GET")

    def do_PUT(self):
        self.handle_any("PUT")

    def do_POST(self):
        self.handle_any("POST")

srv = HTTPServer(("127.0.0.1", 0), H)
with open(os.path.join(os.path.dirname(STATE), "port"), "w") as f:
    f.write(str(srv.server_address[1]))
srv.serve_forever()
EOF

# start_mock <mode> <initial-state-json>
start_mock() {
  if [[ -n "$MOCK_PID" ]]; then kill "$MOCK_PID" 2>/dev/null || true; fi
  rm -f "$WORK/port" "$WORK/requests.jsonl"
  : > "$WORK/requests.jsonl"
  printf '%s' "$2" > "$WORK/state.json"
  python3 -I "$WORK/mock.py" "$WORK/state.json" "$WORK/requests.jsonl" "$1" "$TOKEN" &
  MOCK_PID=$!
  for _ in $(seq 1 50); do [[ -s "$WORK/port" ]] && break; sleep 0.1; done
  API="http://127.0.0.1:$(cat "$WORK/port")/gitlab/api/v4"
}

# run <args...>: runs the script with the mock API; sets rc and out.
run() {
  set +e
  out="$(GITLAB_API_URL="${RUN_API-$API}" GITLAB_PROJECT_ID=24777 GITLAB_API_TOKEN="${RUN_TOKEN-$TOKEN}" \
    "$SCRIPT" "$@" 2>&1)"
  rc=$?
  set -e
}

check() {
  if eval "$2"; then
    echo "PASS: $1"
  else
    echo "FAIL: $1"
    echo "      rc=$rc output:"
    printf '%s\n' "$out" | sed 's/^/      | /'
    failures=$((failures + 1))
  fi
}

# jq-free state query: state_field <key> <scope> <field>
state_field() {
  python3 -I -c 'import json,sys
for v in json.load(open(sys.argv[1])):
    if v["key"]==sys.argv[2] and v["environment_scope"]==sys.argv[3]:
        f=v[sys.argv[4]]; print(str(f).lower() if isinstance(f,bool) else f, end="")' \
    "$WORK/state.json" "$1" "$2" "$3"
}

PEM_CONTENT="$(cat "$PEM"; printf x)"; PEM_CONTENT="${PEM_CONTENT%x}"
STAGING_SEED='{"key":"EC2_IP","value":"10.0.0.9","variable_type":"env_var","protected":true,"masked":false,"environment_scope":"staging"}'
EXISTING='[
 {"key":"EC2_IP","value":"3.3.3.3","variable_type":"env_var","protected":true,"masked":false,"environment_scope":"production"},
 {"key":"SSH_PRIVATE_KEY","value":"old","variable_type":"file","protected":true,"masked":false,"environment_scope":"production"},
 '"$STAGING_SEED"']'

start_mock normal "[$STAGING_SEED]"

# --- argument and environment validation (exit 2, no request sent) ---
run
check "no arguments -> exit 2 with usage" '[[ $rc -eq 2 && "$out" == *"Uso:"* ]]'
run "300.1.1.1" "$PEM"
check "invalid IPv4 -> exit 2" '[[ $rc -eq 2 && "$out" == *"IP"* ]]'
run "54.210.10" "$PEM"
check "incomplete IPv4 -> exit 2" '[[ $rc -eq 2 ]]'
run "$IP" "$WORK/missing.pem"
check "missing key file -> exit 2" '[[ $rc -eq 2 && "$out" == *"missing.pem"* ]]'
echo "not a key" > "$WORK/bad.pem"
run "$IP" "$WORK/bad.pem"
check "file without a private key -> exit 2" '[[ $rc -eq 2 && "$out" == *"clave privada"* ]]'
RUN_TOKEN="" run "$IP" "$PEM"
check "GITLAB_API_TOKEN empty -> exit 2" '[[ $rc -eq 2 && "$out" == *"GITLAB_API_TOKEN"* ]]'
check "validation errors send no request" '[[ ! -s "$WORK/requests.jsonl" ]]'

# --- both variables exist: updated with PUT + filter ---
start_mock normal "$EXISTING"
run "$IP" "$PEM"
check "existing variables -> exit 0" '[[ $rc -eq 0 ]]'
check "prints HTTP 200 OK for both variables" \
  '[[ "$out" == *"EC2_IP"*"HTTP 200 OK"* && "$out" == *"SSH_PRIVATE_KEY"*"HTTP 200 OK"* ]]'
check "EC2_IP production updated to the new IP" '[[ "$(state_field EC2_IP production value)" == "$IP" ]]'
check "SSH_PRIVATE_KEY holds the exact key file content" \
  '[[ "$(state_field SSH_PRIVATE_KEY production value; printf x)" == "${PEM_CONTENT}x" ]]'
check "SSH_PRIVATE_KEY is variable_type=file" '[[ "$(state_field SSH_PRIVATE_KEY production variable_type)" == "file" ]]'
check "both stay protected and unmasked" \
  '[[ "$(state_field EC2_IP production protected)$(state_field SSH_PRIVATE_KEY production masked)" == "truefalse" ]]'
check "staging EC2_IP untouched" '[[ "$(state_field EC2_IP staging value)" == "10.0.0.9" ]]'
check "every PUT carries filter[environment_scope]=production" \
  '[[ "$(grep -c "\"PUT\"" "$WORK/requests.jsonl")" -eq 2 && "$(grep "\"PUT\"" "$WORK/requests.jsonl" | grep -c "\"filter\[environment_scope\]\": \"production\"")" -eq 2 ]]'
check "prints the verified IP" '[[ "$out" == *"$IP"* ]]'
check "output leaks neither the key nor the token" '[[ "$out" != *"fakekeymaterial"* && "$out" != *"$TOKEN"* ]]'

# --- neither variable exists: 404 on PUT -> POST ---
start_mock normal "[$STAGING_SEED]"
run "$IP" "$PEM"
check "missing variables -> exit 0" '[[ $rc -eq 0 ]]'
check "prints HTTP 201 Created for both variables" \
  '[[ "$out" == *"EC2_IP"*"HTTP 201 Created"* && "$out" == *"SSH_PRIVATE_KEY"*"HTTP 201 Created"* ]]'
check "created EC2_IP with scope production" '[[ "$(state_field EC2_IP production value)" == "$IP" ]]'
check "created SSH_PRIVATE_KEY as protected file" \
  '[[ "$(state_field SSH_PRIVATE_KEY production variable_type)$(state_field SSH_PRIVATE_KEY production protected)" == "filetrue" ]]'
check "created key holds the exact file content" \
  '[[ "$(state_field SSH_PRIVATE_KEY production value; printf x)" == "${PEM_CONTENT}x" ]]'
check "staging EC2_IP still untouched after create" '[[ "$(state_field EC2_IP staging value)" == "10.0.0.9" ]]'

# --- failures ---
start_mock unauthorized "$EXISTING"
run "$IP" "$PEM"
check "HTTP 401 -> exit 1 with the status" '[[ $rc -eq 1 && "$out" == *"401"* ]]'

start_mock stale_get "$EXISTING"
run "$IP" "$PEM"
check "EC2_IP readback mismatch -> exit 1" '[[ $rc -eq 1 && "$out" == *"1.1.1.1"* ]]'

RUN_API="http://127.0.0.1:9/gitlab/api/v4" run "$IP" "$PEM"
check "unreachable GitLab -> exit 1" '[[ $rc -eq 1 ]]'

echo
if [[ $failures -gt 0 ]]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "All checks passed"
