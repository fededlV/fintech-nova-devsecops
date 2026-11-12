#!/usr/bin/env bash
# Test for scripts/validate-compose-policy.sh.
# Each case mutates a compliant two-service compose file and checks the exit
# code and the reported violation. No Docker daemon is needed.
set -euo pipefail

REPO="$(git rev-parse --show-toplevel)"
SCRIPT="$REPO/scripts/validate-compose-policy.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

# Compliant baseline: web (published) and db (internal).
write_baseline() {
  cat > "$1" <<'EOF'
services:
  db:
    image: ${REGISTRY_BASE:-docker.io/fededlv}/db${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}
    restart: always
    healthcheck:
      test: ["CMD", "/usr/local/bin/healthcheck.sh", "--connect"]
      interval: 10s
    deploy:
      resources:
        limits:
          cpus: "0.5"
          memory: 512m
  web:
    image: ${REGISTRY_BASE:-docker.io/fededlv}/web${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}
    ports:
      - "${WEB_HTTPS_PORT:-443}:443"
    restart: always
    healthcheck:
      test: ["CMD-SHELL", "wget --spider https://127.0.0.1:443/ || exit 1"]
      interval: 15s
    deploy:
      resources:
        limits:
          cpus: "0.25"
          memory: 128m
EOF
}

# expect <name> <exit code> <output regex> <script argument>...
expect() {
  local name="$1" want_rc="$2" want_re="$3" out rc=0
  out="$("$SCRIPT" "${@:4}" 2>&1)" || rc=$?
  if [[ "$rc" -ne "$want_rc" ]]; then
    echo "FAIL: $name: exit $rc, expected $want_rc"
    echo "$out" | sed 's/^/    /'
    failures=$((failures + 1))
  elif [[ -n "$want_re" ]] && ! grep -Eq -- "$want_re" <<< "$out"; then
    echo "FAIL: $name: output does not match /$want_re/"
    echo "$out" | sed 's/^/    /'
    failures=$((failures + 1))
  else
    echo "ok: $name"
  fi
}

# mutate <name> <exit code> <output regex> <sed expression>...
mutate() {
  local name="$1" want_rc="$2" want_re="$3" file="$WORK/case.yml"
  shift 3
  write_baseline "$file"
  local expr
  for expr in "$@"; do sed -i -E "$expr" "$file"; done
  expect "$name" "$want_rc" "$want_re" "$file"
}

expect "repository docker-compose.yml passes" 0 "" "$REPO/docker-compose.yml"
mutate "baseline passes" 0 "" 's/^$//'

# Ports.
mutate "internal service publishes a port" 1 "db: .*ports" \
  's|^    image: (.*)/db(.*)$|    image: \1/db\2\n    ports:\n      - "3306:3306"|'
mutate "web publishes port 80" 1 "web: .*80" \
  's|- "\$\{WEB_HTTPS_PORT:-443\}:443"|- "80:80"|'
mutate "web publishes a second port" 1 "web: .*ports" \
  's|(- "\$\{WEB_HTTPS_PORT:-443\}:443")|\1\n      - "8443:8443"|'
mutate "web port is not parameterized" 1 "web: .*ports" \
  's|- "\$\{WEB_HTTPS_PORT:-443\}:443"|- "443:443"|'
mutate "web does not publish any port" 1 "web: .*ports" \
  '/^    ports:$/d' '/WEB_HTTPS_PORT/d'
mutate "internal service exposes port 80" 1 "db: .*80" \
  's|^    image: (.*)/db(.*)$|    image: \1/db\2\n    expose:\n      - "80"|'

# Image naming scheme.
mutate "image tag falls back to latest" 1 "db: .*image" \
  's|/db\$\{IMAGE_SUFFIX:-\}:\$\{IMAGE_TAG:\?IMAGE_TAG no definido\}|/db${IMAGE_SUFFIX:-}:${IMAGE_TAG:-latest}|'
mutate "image name does not match the service" 1 "db: .*image" \
  's|/db\$\{IMAGE_SUFFIX|/web${IMAGE_SUFFIX|'
mutate "image is a fixed reference" 1 "web: .*image" \
  's|^    image: .*/web.*$|    image: docker.io/fededlv/web:latest|'
mutate "service has no image" 1 "db: .*image" '/^    image: .*\/db/d'

# Privileges and network isolation.
mutate "privileged container" 1 "db: .*privileged" \
  's|^    image: (.*)/db(.*)$|    image: \1/db\2\n    privileged: true|'
mutate "host network mode" 1 "db: .*network_mode" \
  's|^    image: (.*)/db(.*)$|    image: \1/db\2\n    network_mode: host|'

# Resilience settings.
mutate "restart policy is not always" 1 "db: .*restart" \
  '0,/restart: always/s//restart: unless-stopped/'
mutate "restart policy is missing" 1 "db: .*restart" '0,/restart: always/{/restart: always/d}'
mutate "healthcheck is missing" 1 "db: .*healthcheck" \
  '/^    healthcheck:$/,/^      interval: 10s$/d'
mutate "healthcheck is disabled" 1 "db: .*healthcheck" \
  's|^      test: \["CMD", .*$|      disable: true|'
mutate "healthcheck test is NONE" 1 "db: .*healthcheck" \
  's|^      test: \["CMD", .*$|      test: ["NONE"]|'
mutate "resource limits are missing" 1 "web: .*limits" \
  '/^          cpus: "0.25"$/d' '/^          memory: 128m$/d'
mutate "memory limit is missing" 1 "web: .*memory" '/^          memory: 128m$/d'
mutate "cpu limit is missing" 1 "db: .*cpus" '/^          cpus: "0.5"$/d'

# All violations are reported in one run.
mutate "several violations reported together" 1 "db: .*privileged" \
  's|^    image: (.*)/db(.*)$|    image: \1/db\2\n    privileged: true|' \
  's|- "\$\{WEB_HTTPS_PORT:-443\}:443"|- "80:80"|'
mutate "second violation of the same run" 1 "web: .*80" \
  's|^    image: (.*)/db(.*)$|    image: \1/db\2\n    privileged: true|' \
  's|- "\$\{WEB_HTTPS_PORT:-443\}:443"|- "80:80"|'

# Unusable input is a usage error (exit 2), not a policy pass.
expect "missing file" 2 "" "$WORK/does-not-exist.yml"
printf 'services: [unclosed\n' > "$WORK/broken.yml"
expect "invalid YAML" 2 "" "$WORK/broken.yml"
printf 'volumes: {}\n' > "$WORK/empty.yml"
expect "no services" 2 "services" "$WORK/empty.yml"
expect "more than one file" 2 "usage" "$REPO/docker-compose.yml" "$WORK/empty.yml"

if [[ "$failures" -gt 0 ]]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
