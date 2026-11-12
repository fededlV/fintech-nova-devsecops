#!/usr/bin/env bash
# Keep the newest N versions of each Grupo 16 image repository and remove the rest.
#
# Only images carrying LABEL com.fintechnova.grupo=grupo16 are considered, so images
# of other teams on the shared daemon are never touched. A "version" is an image ID:
# several tags on the same ID count once. Images used by any container (running or
# stopped) are skipped. Untagged (<none>) images are ignored.
#
# Usage: cleanup-old-images.sh [N]   (N: positive integer, default 3)
set -euo pipefail

readonly LABEL="com.fintechnova.grupo=grupo16"
keep="${1:-3}"
if ! [[ "$keep" =~ ^[1-9][0-9]*$ ]]; then
  echo "usage: $0 [N]  (N must be a positive integer, default 3; got '$keep')" >&2
  exit 2
fi

# repo<TAB>tag<TAB>id for every tagged image with the group label.
refs="$(docker image ls --no-trunc --filter "label=$LABEL" \
  --format '{{.Repository}}\t{{.Tag}}\t{{.ID}}' |
  awk -F'\t' '$1 != "<none>" && $2 != "<none>"')"
if [[ -z "$refs" ]]; then
  echo "cleanup: no images with label $LABEL"
  exit 0
fi

# id<TAB>created, with created cut to whole seconds (RFC 3339, UTC) so it sorts as text.
mapfile -t ids < <(cut -f3 <<< "$refs" | sort -u)
created="$(docker image inspect --format '{{.Id}}{{"\t"}}{{.Created}}' "${ids[@]}" |
  awk -F'\t' '{ sub(/\..*$/, "", $2); sub(/Z$/, "", $2); print $1 "\t" $2 }')"

# Rank versions per repository (newest first) and print refs ranked beyond N.
to_remove="$(awk -F'\t' -v OFS='\t' 'NR == FNR { ts[$1] = $2; next }
    { print ts[$3], $1, $2, $3 }' <(printf '%s\n' "$created") <(printf '%s\n' "$refs") |
  sort -t$'\t' -k2,2 -k1,1r -k4,4 |
  awk -F'\t' -v keep="$keep" '
    $2 != repo { repo = $2; n = 0; delete rank }
    !($4 in rank) { rank[$4] = ++n }
    rank[$4] > keep { print $2 ":" $3 }')"

removed=0
skipped=0
while IFS= read -r ref; do
  [[ -n "$ref" ]] || continue
  if [[ -n "$(docker ps -aq --filter "ancestor=$ref")" ]]; then
    echo "cleanup: skip $ref (used by a container)"
    skipped=$((skipped + 1))
    continue
  fi
  docker image rm "$ref" >/dev/null
  echo "cleanup: removed $ref"
  removed=$((removed + 1))
done <<< "$to_remove"

echo "cleanup: kept newest $keep version(s) per repository; removed $removed ref(s), skipped $skipped"
