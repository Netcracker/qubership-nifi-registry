#!/bin/bash
# Tests the Registry upgrade prompt, OpenCode configuration, report, and signature with a stubbed OpenCode.

# shellcheck source=test-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/test-lib.sh"

# The signature starts with the robot face emoji, U+1F916; the scripts keep to ASCII, so it is built from bytes.
ROBOT=$(printf '\xf0\x9f\xa4\x96')

stub_opencode() {
    stub opencode <<'EOF'
#!/bin/bash
case "$1" in
    run)
        printf '%s\n' "$@" >run-args
        printf '%s' "${@: -1}" >prompt
        printf '%s' "$OPENCODE_CONFIG" >config-path
        if [ -f report ]; then
            cp report "$REPORT_FILE"
        fi
        exit "$(cat run-status 2>/dev/null || echo 0)"
        ;;
    db)
        if [[ "${@: -1}" == *"parent_id is null"* ]]; then
            cat main.json
        else
            cat totals.json
        fi
        ;;
esac
EOF
}

setup_run() {
    stub_opencode
    echo '[{"model": "model-a", "effort": "high"}]' >main.json
    echo '[{"input": 105900, "cached": 3927200, "output": 21600, "cost": 0.0834}]' >totals.json
}

run_agent() {
    local version="$1"
    run env -u OPENCODE_CONFIG OPENAI_API_KEY=test-key NIFI_REGISTRY_VERSION="$version" \
        NIFI_REGISTRY_DIGEST=sha256:abc REPORT_FILE=upgrade-temp-data/pr-body.md \
        bash "$SH_DIR/nifi-registry-upgrade-agent.sh"
}

test_the_agent_uses_medium_reasoning_effort() {
    setup_run
    run_agent 2.7.3
    assert_eq 0 "$STATUS" "exit status, output: $OUTPUT"
    assert_eq medium "$(grep -A 1 -x -e --variant run-args | tail -n 1)" "reasoning effort"
}

test_the_prompt_carries_the_target_version_and_digest() {
    setup_run
    run_agent 2.7.3
    assert_contains "$(cat prompt)" "Load nifi-registry-upgrade-skill with the skill tool" "prompt"
    assert_contains "$(cat prompt)" "- Target NiFi Registry version: 2.7.3" "prompt"
    assert_contains "$(cat prompt)" "- SHA256 hash: sha256:abc" "prompt"
}

test_the_signature_sums_the_tokens_and_rounds_the_cost() {
    setup_run
    run_agent 2.7.3
    assert_eq 0 "$STATUS" "exit status, output: $OUTPUT"
    assert_eq "<sub>$ROBOT model-a high in=105.9k cached=3927.2k out=21.6k usd=0.083</sub>" \
        "$(cat upgrade-temp-data/agent-signature.md)" "signature"
}

test_the_signature_leaves_out_an_unknown_effort() {
    setup_run
    echo '[{"model": "model-a", "effort": null}]' >main.json
    run_agent 2.7.3
    assert_contains "$(cat upgrade-temp-data/agent-signature.md)" "$ROBOT model-a in=" "signature"
}

test_the_signature_prints_counts_below_a_thousand_as_they_are() {
    setup_run
    echo '[{"input": 999, "cached": 0, "output": 1000, "cost": 0}]' >totals.json
    run_agent 2.7.3
    assert_contains "$(cat upgrade-temp-data/agent-signature.md)" "in=999 cached=0 out=1k usd=0</sub>" "signature"
}

test_the_signature_rounds_the_cost_to_two_significant_digits() {
    local cost expected
    setup_run
    while read -r cost expected; do
        echo "[{\"input\": 0, \"cached\": 0, \"output\": 0, \"cost\": $cost}]" >totals.json
        run_agent 2.7.3
        assert_contains "$(cat upgrade-temp-data/agent-signature.md)" "usd=$expected</sub>" "signature for cost $cost"
    done <<'EOF'
1.234 1.2
9.96 10
123.4 120
0.0995 0.1
0.000456 0.00046
EOF
}

test_a_failed_agent_run_keeps_its_exit_status_and_still_writes_the_signature() {
    setup_run
    echo 3 >run-status
    run_agent 2.7.3
    assert_eq 3 "$STATUS" "exit status"
    assert_contains "$(cat upgrade-temp-data/agent-signature.md)" "model-a high" "signature"
}

test_a_run_without_a_model_response_writes_no_signature() {
    setup_run
    echo '[]' >main.json
    run_agent 2.7.3
    assert_eq 0 "$STATUS" "exit status"
    assert_contains "$OUTPUT" "::warning::Cannot read the token usage of the agent" "output"
    assert_file_missing upgrade-temp-data/agent-signature.md
}

test_a_missing_report_is_warned_about() {
    setup_run
    run_agent 2.7.3
    assert_contains "$OUTPUT" "::warning::The agent did not write the report to upgrade-temp-data/pr-body.md" "output"
}

test_a_written_report_is_not_warned_about() {
    setup_run
    echo "Upgraded." >report
    run_agent 2.7.3
    assert_eq "Upgraded." "$(cat upgrade-temp-data/pr-body.md)" "report"
    assert_not_contains "$OUTPUT" "did not write the report" "output"
}

test_the_prompt_uses_prepared_reference_files_and_updates_openapi() {
    setup_run
    run_agent 2.7.3
    assert_eq 0 "$STATUS" "exit status, output: $OUTPUT"
    assert_contains "$(cat prompt)" "upgrade-temp-data/nifi-registry-files-to-compare/" "prompt"
    assert_contains "$(cat prompt)" "-DskipUnitTests=true -Dgpg.skip=true" "prompt"
    assert_contains "$(cat prompt)" "-Dexec.args=--output-dir ./docs/openapi" "prompt"
    assert_eq "$PWD/.github/opencode/opencode.json" "$(cat config-path)" "configuration path"
}

test_the_agent_requires_an_openai_key() {
    setup_run
    run env -u OPENAI_API_KEY NIFI_REGISTRY_VERSION=2.7.3 NIFI_REGISTRY_DIGEST=sha256:abc \
        bash "$SH_DIR/nifi-registry-upgrade-agent.sh"
    assert_eq 1 "$STATUS" "exit status"
    assert_contains "$OUTPUT" "OPENAI_API_KEY is not set" "output"
    assert_file_missing prompt
}

run_tests
