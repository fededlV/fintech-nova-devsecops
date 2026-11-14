#!/usr/bin/env bash
# Idempotent provisioning of the production EC2 (Amazon Linux 2023), run by
# deploy-production over SSH (docs/ESPECIFICACION.md Part V.2.C, step 4).
#
# Usage: bash provision-ec2.sh <compose_version>   (for example v2.40.3)
#
# - Docker from the Amazon Linux repositories (dnf), enabled and started.
# - Docker Compose v2 plugin: the official binary for the machine architecture,
#   pinned to <compose_version> and checked against its published SHA-256.
#   Nothing is downloaded when that version is already installed.
set -euo pipefail

COMPOSE_VERSION="${1:?Usage: $0 <compose_version>}"
PLUGIN=/usr/local/lib/docker/cli-plugins/docker-compose

if ! command -v docker >/dev/null 2>&1; then
  echo "INFO: installing Docker with dnf."
  sudo dnf install -y -q docker
fi
sudo systemctl enable --now docker >/dev/null

current="$(sudo docker compose version --short 2>/dev/null || true)"
if [[ "$current" != "${COMPOSE_VERSION#v}" ]]; then
  url="https://github.com/docker/compose/releases/download/$COMPOSE_VERSION/docker-compose-linux-$(uname -m)"
  echo "INFO: installing Docker Compose $COMPOSE_VERSION (found: ${current:-none})."
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL --retry 3 --connect-timeout 10 --max-time 120 -o "$tmp/docker-compose" "$url"
  curl -fsSL --retry 3 --connect-timeout 10 --max-time 30 -o "$tmp/docker-compose.sha256" "$url.sha256"
  expected="$(awk '{print $1}' "$tmp/docker-compose.sha256")"
  actual="$(sha256sum "$tmp/docker-compose" | awk '{print $1}')"
  if [[ -z "$expected" || "$expected" != "$actual" ]]; then
    echo "ERROR: SHA-256 mismatch for $url (expected ${expected:-<empty>}, got $actual)." >&2
    exit 1
  fi
  sudo install -D -m 755 "$tmp/docker-compose" "$PLUGIN"
fi

echo "INFO: Docker $(sudo docker version --format '{{.Server.Version}}'), Docker Compose $(sudo docker compose version --short)"
