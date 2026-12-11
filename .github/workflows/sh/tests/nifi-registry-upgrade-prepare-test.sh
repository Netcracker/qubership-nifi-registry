#!/bin/bash
# Tests extraction from the current and target Registry images with a stubbed Docker CLI.

# shellcheck source=test-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/test-lib.sh"

CURRENT_DIGEST=sha256:$(printf '%064d' 0)
TARGET_DIGEST=sha256:$(printf '%064d' 1)
REFERENCE_DIR=upgrade-temp-data/nifi-registry-files-to-compare
EXTRACTOR=.claude/skills/nifi-registry-upgrade-skill/scripts/getFilesFromDocker.sh

setup_images() {
    printf "ARG NIFI_REGISTRY_VERSION='2.7.2'\nARG NIFI_REGISTRY_VERSION_SHA256='%s'\n" "$CURRENT_DIGEST" >Dockerfile
    mkdir -p "$(dirname "$EXTRACTOR")"
    cp "$SH_DIR/../../../$EXTRACTOR" "$EXTRACTOR"
    stub docker <<'EOF'
#!/bin/bash
set -euo pipefail
case "$1" in
    create)
        printf '%s\n' "$2" >> images
        echo "container-$(wc -l < images | tr -d ' ')"
        ;;
    cp)
        if [[ "$2" == */conf/. ]]; then
            [[ ! -f fail-copy ]] || exit 1
            printf '%s\n' "$2" > "$3/logback.xml"
            [[ -f omit-properties ]] || printf '%s\n' "$2" > "$3/nifi-registry.properties"
        else
            printf '%s\n' "$2" > "$3/start.sh"
        fi
        ;;
    rm) printf '%s\n' "$3" >> removed ;;
    *) exit 1 ;;
esac
EOF
}

run_prepare() {
    run env NIFI_REGISTRY_VERSION=2.8.0 NIFI_REGISTRY_DIGEST="$TARGET_DIGEST" \
        bash "$SH_DIR/nifi-registry-upgrade-prepare.sh"
}

test_both_images_are_pinned_and_extracted_into_version_directories() {
    setup_images
    run_prepare
    assert_eq 0 "$STATUS" "exit status, output: $OUTPUT"
    assert_eq "apache/nifi-registry:2.7.2@$CURRENT_DIGEST
apache/nifi-registry:2.8.0@$TARGET_DIGEST" "$(cat images)" "Docker image references"
    assert_eq "container-1:/opt/nifi-registry/scripts/." \
        "$(cat "$REFERENCE_DIR/scripts/2.7.2/start.sh")" "current scripts"
    assert_eq "container-2:/opt/nifi-registry/nifi-registry-current/conf/." \
        "$(cat "$REFERENCE_DIR/config/2.8.0/nifi-registry.properties")" "target configuration"
    assert_eq "container-1
container-2" "$(cat removed)" "removed containers"
}

test_a_missing_current_digest_stops_before_docker_runs() {
    setup_images
    echo "ARG NIFI_REGISTRY_VERSION='2.7.2'" >Dockerfile
    run_prepare
    assert_eq 1 "$STATUS" "exit status"
    assert_contains "$OUTPUT" "Cannot read the current Apache NiFi Registry image version and digest" "output"
    assert_file_missing images
}

test_a_failed_docker_copy_removes_the_container() {
    setup_images
    touch fail-copy
    run_prepare
    assert_eq 1 "$STATUS" "exit status"
    assert_eq "container-1" "$(cat removed)" "removed container"
}

test_missing_reference_config_fails_the_extraction() {
    setup_images
    touch omit-properties
    run_prepare
    assert_eq 1 "$STATUS" "exit status"
    assert_contains "$OUTPUT" "Missing NiFi Registry configuration files" "output"
    assert_eq "container-1" "$(cat removed)" "removed container"
}

test_the_skill_can_still_extract_by_tag() {
    setup_images
    run bash "$EXTRACTOR" 2.7.2 2.8.0
    assert_eq 0 "$STATUS" "exit status, output: $OUTPUT"
    assert_eq "apache/nifi-registry:2.7.2
apache/nifi-registry:2.8.0" "$(cat images)" "Docker image references"
}

run_tests
