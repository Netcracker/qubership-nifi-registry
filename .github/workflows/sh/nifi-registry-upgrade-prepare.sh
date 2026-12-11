#!/bin/bash
# Extracts reference files from the exact Docker images used for the upgrade.
set -euo pipefail

: "${NIFI_REGISTRY_VERSION:?NIFI_REGISTRY_VERSION is not set}"
: "${NIFI_REGISTRY_DIGEST:?NIFI_REGISTRY_DIGEST is not set}"

current=$(sed -n "s/^ARG NIFI_REGISTRY_VERSION='\([0-9.]*\)'$/\1/p" Dockerfile)
current_digest=$(sed -n "s/^ARG NIFI_REGISTRY_VERSION_SHA256='\(sha256:[0-9a-f]*\)'$/\1/p" Dockerfile)
if [[ ! "$current" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$current_digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "::error::Cannot read the current Apache NiFi Registry image version and digest from Dockerfile." >&2
    exit 1
fi

bash .claude/skills/nifi-registry-upgrade-skill/scripts/getFilesFromDocker.sh \
    "$current@$current_digest" "$NIFI_REGISTRY_VERSION@$NIFI_REGISTRY_DIGEST"
