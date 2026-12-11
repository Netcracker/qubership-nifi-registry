#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <old_version[@sha256:digest]> <new_version[@sha256:digest]>" >&2
    exit 1
fi

extract_files_for_version() (
    local ref="$1" version="${1%%@*}"
    local base_dir="upgrade-temp-data/nifi-registry-files-to-compare"
    local scripts_dir="$base_dir/scripts/$version" config_dir="$base_dir/config/$version"
    local container

    if [[ ! "$ref" =~ ^[0-9]+\.[0-9]+\.[0-9]+(@sha256:[0-9a-f]{64})?$ ]]; then
        echo "Invalid NiFi Registry image reference: $ref" >&2
        return 1
    fi

    mkdir -p "$scripts_dir" "$config_dir"
    echo "Extracting reference files from apache/nifi-registry:$ref"
    container=$(docker create "apache/nifi-registry:$ref")
    trap 'docker rm -f "$container" >/dev/null || true' EXIT

    docker cp "$container:/opt/nifi-registry/scripts/." "$scripts_dir/"
    docker cp "$container:/opt/nifi-registry/nifi-registry-current/conf/." "$config_dir/"
    if [[ ! -s "$config_dir/logback.xml" || ! -s "$config_dir/nifi-registry.properties" ]]; then
        echo "Missing NiFi Registry configuration files in apache/nifi-registry:$ref" >&2
        return 1
    fi
)

extract_files_for_version "$1"
extract_files_for_version "$2"
