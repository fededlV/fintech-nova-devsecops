#!/usr/bin/env bash
# check() evaluates its condition later, so single quotes are intentional.
# shellcheck disable=SC2016
# Test for scripts/production/deploy-remote.sh (the part of deploy-production
# that runs on the EC2). `sudo` and `docker` are replaced by stubs on PATH that
# record every call and emulate a Docker config directory, so no daemon, no
# registry and no root access are needed.
set -euo pipefail

REPO="$(git rev-parse --show-toplevel)"
SCRIPT="$REPO/scripts/production/deploy-remote.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0
TOKEN="dckr_pat_test_token_123"

mkdir -p "$WORK/bin" "$WORK/deploy"
cp "$SCRIPT" "$WORK/deploy/deploy.sh"

# sudo stub: run the command as the current user.
cat > "$WORK/bin/sudo" <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF

# docker stub. FAIL_STEP=pull|up makes that compose step fail.
# login stores the token in $DOCKER_CONFIG/config.json, logout removes it.
cat > "$WORK/bin/docker" <<'EOF'
#!/usr/bin/env bash
echo "docker $* | DOCKER_CONFIG=${DOCKER_CONFIG:-<unset>} | cwd=$PWD" >> "$CALLS"
case "$1" in
  login)
    token="$(cat)"
    printf '{"auths":{"https://index.docker.io/v1/":{"auth":"%s"}}}' "$token" > "$DOCKER_CONFIG/config.json"
    ;;
  logout)
    rm -f "$DOCKER_CONFIG/config.json"
    ;;
  compose)
    [[ "$2" == "${FAIL_STEP:-}" ]] && { echo "stub: compose $2 failed" >&2; exit 18; }
    ;;
esac
exit 0
EOF
chmod +x "$WORK/bin/"*

# run <fail-step>: sets rc and out.
run() {
  rm -rf "$WORK/cfg"
  : > "$WORK/calls"
  set +e
  out="$(printf '%s' "$TOKEN" | PATH="$WORK/bin:$PATH" CALLS="$WORK/calls" FAIL_STEP="$1" \
    bash "$WORK/deploy/deploy.sh" fededlv "$WORK/cfg" 300 2>&1)"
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
    echo "      calls:"
    sed 's/^/      | /' "$WORK/calls"
    failures=$((failures + 1))
  fi
}

calls() { cat "$WORK/calls"; }

run ""
check "successful deploy -> exit 0" '[[ $rc -eq 0 ]]'
check "login, pull, up --wait, logout in that order" \
  '[[ "$(calls | sed "s/ |.*//" | cut -d" " -f2,3 | tr "\n" ",")" == "login -u,compose pull,compose up,compose ps,logout," ]]'
check "up uses --remove-orphans --wait and the timeout" '[[ "$(calls)" == *"compose up -d --remove-orphans --wait --wait-timeout 300"* ]]'
check "every docker call uses the job-scoped DOCKER_CONFIG" '[[ "$(grep -vc "DOCKER_CONFIG=$WORK/cfg |" "$WORK/calls")" -eq 0 ]]'
check "compose runs in the deploy directory" '[[ "$(grep "compose pull" "$WORK/calls")" == *"cwd=$WORK/deploy" ]]'
check "config directory removed after success" '[[ ! -e "$WORK/cfg" ]]'
check "token never printed" '[[ "$out" != *"$TOKEN"* ]]'

run pull
check "failed pull -> job fails" '[[ $rc -ne 0 ]]'
check "failed pull -> up never runs" '[[ "$(calls)" != *"compose up"* ]]'
check "failed pull -> logout still runs" '[[ "$(calls)" == *"docker logout"* ]]'
check "failed pull -> no token left on disk" '[[ ! -e "$WORK/cfg" ]] && ! grep -rqs "$TOKEN" "$WORK"/cfg'

run up
check "failed up -> exit code of the deploy, not of the cleanup" '[[ $rc -ne 0 ]]'
check "failed up -> shows compose ps -a" '[[ "$(calls)" == *"compose ps -a"* && "$out" == *"ERROR"* ]]'
check "failed up -> logout runs and config removed" '[[ "$(calls)" == *"docker logout"* && ! -e "$WORK/cfg" ]]'

set +e
out="$(PATH="$WORK/bin:$PATH" CALLS="$WORK/calls" bash "$WORK/deploy/deploy.sh" 2>&1)"
rc=$?
set -e
check "missing arguments -> exit 2" '[[ $rc -eq 2 ]]'

echo
if [[ $failures -gt 0 ]]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "All checks passed"
