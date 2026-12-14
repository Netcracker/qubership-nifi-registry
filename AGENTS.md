# qubership-nifi-registry agent instructions

## OpenAPI checks

When updating `docs/openapi/openapi.json` or investigating the `openapi-spec-check` workflow, download the
`openapi-reports` artifact from the workflow run. Review `lint-issues.json` for lint findings and
`compatibility-issues.json` for breaking changes. If a check is incomplete, start with `check-failures.json`
and consult any available reports.

- For lint findings, review `proposed-openapi-lint-exceptions.yml` and apply accepted changes to
  `docs/openapi/openapi-lint-exceptions.yml`. An approval matches the same severity, code, path, and message
  across Registry versions for the same linter and ruleset. The `registryVersion` field records the Registry
  version for which the finding was approved.
- For breaking changes, review `proposed-openapi-compatibility-exceptions.yml` and apply accepted changes to
  `docs/openapi/openapi-compatibility-exceptions.yml`. Each approval applies to the exact
  `previousRegistryVersion` and `currentRegistryVersion` pair.
- Replace each accepted entry's placeholder `reason` with the rationale for accepting the finding. Review
  `unused-lint-exceptions.json` and `unused-compatibility-exceptions.json` when present before removing approvals.
