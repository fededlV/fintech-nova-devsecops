#!/usr/bin/env bash
# Runs on the production EC2 (as ec2-user), copied there by deploy-production
# next to docker-compose.yml, .env and envs/ (docs/ESPECIFICACION.md Part V.2.C,
# step 6).
#
# Usage: printf '%s' "$DOCKERHUB_TOKEN_RO" | bash deploy.sh <dockerhub_user> <config_dir> [wait_timeout_s]
#
# The Docker Hub token arrives on stdin and is stored only in <config_dir>, a
# job-scoped DOCKER_CONFIG owned by root: /root/.docker/config.json is never
# written. logout and the removal of <config_dir> run on every exit, also when
# pull or up fail, and the script keeps the exit code of the deploy (E-07).
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <dockerhub_user> <config_dir> [wait_timeout_s]" >&2
  exit 2
fi
DOCKERHUB_USER="$1"
CONFIG_DIR="$2"
WAIT_TIMEOUT_S="${3:-300}"
cd "$(dirname "$0")"

dock() {
  sudo env DOCKER_CONFIG="$CONFIG_DIR" docker "$@"
}

cleanup() {
  dock logout >/dev/null 2>&1 || true
  sudo rm -rf "$CONFIG_DIR"
}
trap cleanup EXIT

sudo install -d -m 700 "$CONFIG_DIR"
dock login -u "$DOCKERHUB_USER" --password-stdin
dock compose pull
# Container logs are not printed: they may contain connection details.
if ! dock compose up -d --remove-orphans --wait --wait-timeout "$WAIT_TIMEOUT_S"; then
  echo "ERROR: the stack did not become healthy (a service failed its healthcheck or the ${WAIT_TIMEOUT_S} s timeout expired)." >&2
  dock compose ps -a
  exit 1
fi
dock compose ps
