#!/usr/bin/env bash
# Local baseline scan (PLAN.md task 1.1, reused for the task 5.1 "before vs. after" run).
#
# Runs, with the pinned tool versions from docs/ESPECIFICACION.md:
#   - trivy image  on the 7 images, pinned by digest (read from the registry, not the daemon)
#   - trivy fs     on the repository sources (dependency manifests)
#   - trivy config on the 7 Dockerfiles
#   - hadolint     on the 7 Dockerfiles (default rules, no .hadolint.yaml yet)
#
# Report-only: every tool runs with exit code 0 on findings. The script fails only
# if a tool cannot run or a report is missing.
#
# Usage: scripts/scan-baseline.sh <out_dir> [images_file]
#   TRIVY_FS_OFFLINE=1 adds --offline-scan to trivy fs, so Trivy does not query
#   Maven Central for api-facturas (avoids the 429 block, ERRORES.md E-03) at the
#   cost of missing versions managed by remote parent POMs/BOMs.
#   TRIVY_REUSE_DB=1 skips the DB download and reuses the DBs already cached in the
#   volume, so two runs (task 5.1: Part 1 and Part 2) scan with the same DB.
#   IMAGES_ONLY=1 runs only trivy image (trivy fs, trivy config and hadolint read the
#   current sources, which do not belong to the images being compared).
#   images_file: lines "<service> <image@sha256:...>". Default: the Part 1 baseline
#   digests recorded in docs/evidencia/parte1-digests.md.
set -euo pipefail

TRIVY_IMAGE="aquasec/trivy:0.75.0"
HADOLINT_IMAGE="hadolint/hadolint:v2.15.1"
DB_REPO="public.ecr.aws/aquasecurity/trivy-db"
JAVA_DB_REPO="public.ecr.aws/aquasecurity/trivy-java-db"
SERVICES=(web db api-clientes api-pagos api-facturas api-transacciones api-tarjetas)

OUT_DIR="${1:?usage: $0 <out_dir> [images_file]}"
IMAGES_FILE="${2:-}"
REPO_ROOT="$(git rev-parse --show-toplevel)"
CACHE_VOLUME="trivy-cache-baseline"

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

declare -A IMAGES
if [[ -n "$IMAGES_FILE" ]]; then
  while read -r svc ref; do
    [[ -z "$svc" || "$svc" == \#* ]] && continue
    IMAGES[$svc]="$ref"
  done < "$IMAGES_FILE"
else
  IMAGES=(
    [web]="docker.io/fededlv/web@sha256:0a83447897e4d785b6d92b0634a217b2b9a2c04980254ad4966de98d90ae9fdc"
    [db]="docker.io/fededlv/db@sha256:913a572207c2d7c49ef230dab97ba701177e9daf8a7060deabb49f3e59ef44b4"
    [api-clientes]="docker.io/fededlv/api-clientes@sha256:df0dfa6382a1f6f0a4436a4b449d2f0dcd3a892ddbfb3c91842b460a491f438f"
    [api-pagos]="docker.io/fededlv/api-pagos@sha256:a485a763a60fc7903780a3ee09e0ce14e0a7c7c20704e56a209eeb98154ce2fd"
    [api-facturas]="docker.io/fededlv/api-facturas@sha256:dfbdb6ecada735c9826cd6f4dcdf2c65cd854554e5eac0a292affbca3b8b231a"
    [api-transacciones]="docker.io/fededlv/api-transacciones@sha256:163b8bfb3216ce90cb8ad8c9343d91e873a98feb923836d9dffe7b9830a25844"
    [api-tarjetas]="docker.io/fededlv/api-tarjetas@sha256:ef20d0d0e0bcbb893ea78b11d4dfea86fc9ffea2638c4e02aee4bd8abbce96a7"
  )
fi

trivy() {
  docker run --rm \
    -v "$CACHE_VOLUME:/root/.cache/trivy" \
    -v "$REPO_ROOT:/src:ro" \
    -v "$OUT_DIR:/out" \
    -w /src \
    "$TRIVY_IMAGE" "$@"
}

if [[ "${TRIVY_REUSE_DB:-0}" == "1" ]]; then
  echo "== Reusing the cached Trivy DBs (no update)"
else
  echo "== Trivy DB update"
  trivy image --download-db-only --db-repository "$DB_REPO"
  trivy image --download-java-db-only --java-db-repository "$JAVA_DB_REPO"
fi
trivy --version > "$OUT_DIR/trivy-version.txt"
cat "$OUT_DIR/trivy-version.txt"

COMMON=(--skip-db-update --skip-java-db-update --skip-version-check --exit-code 0)
FS_EXTRA=()
[[ "${TRIVY_FS_OFFLINE:-0}" == "1" ]] && FS_EXTRA=(--offline-scan)

for svc in "${SERVICES[@]}"; do
  ref="${IMAGES[$svc]:?no image for $svc}"
  echo "== trivy image $svc ($ref)"
  trivy image "${COMMON[@]}" --image-src remote --format json \
    --output "/out/trivy-image-$svc.json" "$ref"
  trivy convert --format table --output "/out/trivy-image-$svc.txt" \
    "/out/trivy-image-$svc.json"
done

if [[ "${IMAGES_ONLY:-0}" == "1" ]]; then
  for svc in "${SERVICES[@]}"; do
    [[ -s "$OUT_DIR/trivy-image-$svc.json" ]] || { echo "missing report: trivy-image-$svc.json" >&2; exit 1; }
  done
  echo "== Done (images only). Reports in $OUT_DIR"
  exit 0
fi

echo "== trivy fs (dependencies)"
trivy fs "${COMMON[@]}" "${FS_EXTRA[@]}" --scanners vuln --format json --output /out/trivy-fs.json .
trivy convert --format table --output /out/trivy-fs.txt /out/trivy-fs.json

echo "== trivy config (Dockerfiles)"
for svc in "${SERVICES[@]}"; do
  trivy config --skip-version-check --exit-code 0 --format json \
    --output "/out/trivy-config-$svc.json" "$svc/Dockerfile"
  trivy convert --format table --output "/out/trivy-config-$svc.txt" \
    "/out/trivy-config-$svc.json"
done

echo "== hadolint"
: > "$OUT_DIR/hadolint.txt"
for svc in "${SERVICES[@]}"; do
  {
    echo "### $svc/Dockerfile"
    docker run --rm -i "$HADOLINT_IMAGE" hadolint --no-fail - < "$REPO_ROOT/$svc/Dockerfile" || true
    echo
  } >> "$OUT_DIR/hadolint.txt"
  docker run --rm -i "$HADOLINT_IMAGE" hadolint --no-fail --format json - \
    < "$REPO_ROOT/$svc/Dockerfile" > "$OUT_DIR/hadolint-$svc.json"
done
docker run --rm "$HADOLINT_IMAGE" hadolint --version > "$OUT_DIR/hadolint-version.txt"

for svc in "${SERVICES[@]}"; do
  for f in "trivy-image-$svc.json" "trivy-config-$svc.json" "hadolint-$svc.json"; do
    [[ -s "$OUT_DIR/$f" ]] || { echo "missing report: $f" >&2; exit 1; }
  done
done
[[ -s "$OUT_DIR/trivy-fs.json" ]] || { echo "missing report: trivy-fs.json" >&2; exit 1; }

echo "== Done. Reports in $OUT_DIR"
