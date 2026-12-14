#!/bin/bash
# Runs the upgrade skill and saves its pull request report and model usage.
set -euo pipefail

# shellcheck source=nifi-registry-upgrade-signature.sh
. "$(dirname "${BASH_SOURCE[0]}")/nifi-registry-upgrade-signature.sh"

: "${NIFI_REGISTRY_VERSION:?NIFI_REGISTRY_VERSION is not set}"
: "${NIFI_REGISTRY_DIGEST:?NIFI_REGISTRY_DIGEST is not set}"
: "${OPENAI_API_KEY:?OPENAI_API_KEY is not set}"
export OPENCODE_CONFIG="${OPENCODE_CONFIG:-$PWD/.github/opencode/opencode.json}"

report_file="${REPORT_FILE:-upgrade-temp-data/pr-body.md}"
signature_file="${SIGNATURE_FILE:-upgrade-temp-data/agent-signature.md}"
mkdir -p "$(dirname "$report_file")" "$(dirname "$signature_file")"
run_start_ms=$(current_time_ms)

prompt=$(
    cat <<EOF
Upgrade Apache NiFi Registry to version $NIFI_REGISTRY_VERSION.
Load nifi-registry-upgrade-skill with the skill tool and follow its steps in order.

Inputs for the "Get versions" step:
- Target NiFi Registry version: $NIFI_REGISTRY_VERSION
- SHA256 hash: $NIFI_REGISTRY_DIGEST

This is a non-interactive GitHub Actions run. Use the reference files already prepared in
upgrade-temp-data/nifi-registry-files-to-compare/ for the "Fetch reference files" step.
Docker is unavailable. In the "Build" step, run the Maven build with -DskipUnitTests=true -Dgpg.skip=true.
The existing PR CI runs the full suite, including tests that require Docker.
For "Update OpenAPI specification", pass '-Dexec.args=--output-dir ./docs/openapi' to Maven.

Leave changes in the working tree for the workflow to open the pull request. Change only
product files required for this upgrade. At the repository root, edit only Dockerfile and
pom.xml. Leave agent instructions, CI, repository settings, and linter configuration alone.

Write the pull request description to $report_file in about 10 lines before the workflow
adds its footer. State the current and target versions.
Include any compatibility impact or concrete reviewer action and omit the file list.
Use one line per material check with its name, outcome, and any coverage gap. Identify
checks left to PR CI as pending. Omit commands, flags, and routine warnings.
Use plain paragraphs when the description fits in two. Otherwise use only the headings
"What" and "Testing" at level two, and omit empty sections.
EOF
)

timeout -k 5s 30s opencode models openai --refresh </dev/null >/dev/null \
    || printf 'OpenCode model catalog refresh failed with exit status %s.\n' "$?"

run_status=0
opencode run --auto --variant medium "$prompt" || run_status=$?
if [ ! -s "$report_file" ]; then
    echo "::warning::The agent did not write the report to $report_file."
fi
save_signature "$signature_file" "$run_start_ms"
exit "$run_status"
