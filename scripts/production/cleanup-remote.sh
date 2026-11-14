#!/usr/bin/env bash
# Runs on the production EC2 from the after_script of deploy-production
# (docs/ESPECIFICACION.md Part V.2.C, step 7), sent over `ssh ... bash -s`.
#
# Usage: bash -s -- <job_config_dir> < cleanup-remote.sh
#
# Covers a deploy cut before deploy-remote.sh could clean up: removes the
# job-scoped Docker config, logs out the root default config, and reports,
# without printing any content, how many registry credentials are left.
set -u

CONFIG_DIR="${1:?Usage: $0 <job_config_dir>}"
ROOT_CONFIG=/root/.docker/config.json

sudo rm -rf "$CONFIG_DIR"
sudo docker logout >/dev/null 2>&1 || true

left="$(sudo grep -c '"auth"' "$ROOT_CONFIG" 2>/dev/null)"
if sudo test -e "$CONFIG_DIR"; then present=yes; else present=no; fi
echo "INFO: registry credentials in $ROOT_CONFIG on the EC2: ${left:-0}; job config dir present: $present"
