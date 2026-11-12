#!/usr/bin/env bash
# Controlled test for scripts/cleanup-old-images.sh.
# Runs against a throwaway Docker-in-Docker daemon so no real image is touched.
set -euo pipefail

REPO="$(git rev-parse --show-toplevel)"
SCRIPT="$REPO/scripts/cleanup-old-images.sh"
DIND_IMAGE="docker:29.1.3-dind"
NAME="cleanup-test-$$"
WORK="$(mktemp -d)"
failures=0
ORIG_DOCKER_HOST="${DOCKER_HOST-}"

# The dind container lives on the original daemon, not on the DOCKER_HOST exported below.
cleanup() {
  if [[ -n "$ORIG_DOCKER_HOST" ]]; then
    DOCKER_HOST="$ORIG_DOCKER_HOST" docker rm -fv "$NAME" >/dev/null 2>&1 || true
  else
    env -u DOCKER_HOST docker rm -fv "$NAME" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

docker run -d --privileged --name "$NAME" -e DOCKER_TLS_CERTDIR= \
  -p 127.0.0.1::2375 "$DIND_IMAGE" >/dev/null
port="$(docker port "$NAME" 2375/tcp | head -1 | awk -F: '{print $NF}')"
export DOCKER_HOST="tcp://127.0.0.1:$port"
for _ in $(seq 1 30); do docker info >/dev/null 2>&1 && break; sleep 1; done
docker info >/dev/null 2>&1 || { echo "dind daemon not ready" >&2; exit 1; }

# build_image <repo:tag> <label|nolabel> <content>
build_image() {
  local dir="$WORK/ctx"
  rm -rf "$dir" && mkdir -p "$dir"
  printf '%s\n' "$3" > "$dir/v"
  {
    echo "FROM scratch"
    [[ "$2" == "label" ]] && echo "LABEL com.fintechnova.grupo=grupo16"
    echo "COPY v /v"
  } > "$dir/Dockerfile"
  docker build -q -t "$1" "$dir" >/dev/null 2>&1
  sleep 1.1 # distinct creation timestamps (second resolution)
}

exists() { docker image inspect "$1" >/dev/null 2>&1; }
expect_present() { exists "$1" || { echo "FAIL: $1 should be present"; failures=$((failures + 1)); }; }
expect_absent() {
  if exists "$1"; then echo "FAIL: $1 should be removed"; failures=$((failures + 1)); fi
}

for i in 1 2 3 4 5; do
  build_image "reg/svc-a-grupo16:v$i" label "a$i"
  build_image "reg/other-team:v$i" nolabel "o$i"
  build_image "reg/svc-c-grupo16:v$i" label "c$i"
done
for i in 1 2; do build_image "reg/svc-b-grupo16:v$i" label "b$i"; done
docker tag reg/svc-a-grupo16:v5 reg/svc-a-grupo16:release   # same version, two tags
docker tag reg/svc-a-grupo16:v1 reg/svc-a-grupo16:old-alias # old version, two tags
docker create --name "in-use" reg/svc-c-grupo16:v1 /v >/dev/null

echo "== invalid arguments are rejected without removing anything"
for arg in abc 0 -1 3x; do
  if "$SCRIPT" "$arg" >/dev/null 2>&1; then
    echo "FAIL: argument '$arg' accepted"; failures=$((failures + 1))
  fi
done
expect_present reg/svc-a-grupo16:v1

echo "== default run keeps the newest 3 versions per repository"
"$SCRIPT"
expect_absent reg/svc-a-grupo16:v1
expect_absent reg/svc-a-grupo16:old-alias
expect_absent reg/svc-a-grupo16:v2
for t in v3 v4 v5 release; do expect_present "reg/svc-a-grupo16:$t"; done
for t in v1 v2; do expect_present "reg/svc-b-grupo16:$t"; done
for i in 1 2 3 4 5; do expect_present "reg/other-team:v$i"; done
expect_present reg/svc-c-grupo16:v1 # used by a container: skipped
expect_absent reg/svc-c-grupo16:v2
for t in v3 v4 v5; do expect_present "reg/svc-c-grupo16:$t"; done

echo "== N=1 keeps only the newest version"
"$SCRIPT" 1
expect_absent reg/svc-b-grupo16:v1
expect_present reg/svc-b-grupo16:v2
for t in v5 release; do expect_present "reg/svc-a-grupo16:$t"; done
for t in v3 v4; do expect_absent "reg/svc-a-grupo16:$t"; done
for i in 1 2 3 4 5; do expect_present "reg/other-team:v$i"; done

echo "== second run is idempotent"
"$SCRIPT" 1

if ((failures > 0)); then
  echo "RESULT: $failures failure(s)"
  exit 1
fi
echo "RESULT: all checks passed"
