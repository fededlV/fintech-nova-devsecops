#!/usr/bin/env bash
# Local pre-scan of the 6 Etapa B images with the scan-images gate flags.
set -uo pipefail
REPO="$(git rev-parse --show-toplevel)"
OUT="$(mkdir -p "${1:?usage: $0 <out_dir>}" && cd "$1" && pwd)"
cd "$REPO"
for svc in db api-clientes api-pagos api-facturas api-transacciones api-tarjetas; do
  img="prescan/$svc:local"
  echo "== build $svc"
  if ! docker build --pull -q --build-arg "SECURITY_PATCH_DATE=$(date -u +%Y-%m-%d)" -t "$img" -f "$svc/Dockerfile" "$svc/" > "$OUT/build-$svc.log" 2>&1; then
    echo "BUILD FAILED $svc"; tail -20 "$OUT/build-$svc.log"; continue
  fi
  echo "== gate $svc"
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
    -v trivy-cache-baseline:/root/.cache/trivy -v "$REPO:/src:ro" -w /src \
    aquasec/trivy:0.75.0 image --image-src docker --skip-version-check \
    --db-repository public.ecr.aws/aquasecurity/trivy-db \
    --java-db-repository public.ecr.aws/aquasecurity/trivy-java-db \
    --severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml \
    --exit-code 1 "$img" > "$OUT/gate-$svc.txt" 2>&1
  echo "GATE $svc exit=$?"
done
