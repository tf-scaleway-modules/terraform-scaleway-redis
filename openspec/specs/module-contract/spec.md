# module-contract Specification

## Purpose
Supported tool and provider versions, input and output contract, write-only ephemeral admin password, what lands in state, and the unit, integration and CI test contract of the module.

## Requirements

### Requirement: Supported tool and provider versions
The module SHALL declare `required_version = ">= 1.11.0"` and the provider `scaleway/scaleway` with version constraint `~> 2.89` in `versions.tf`, because `password_wo` exists from provider 2.69.0. Both OpenTofu and Terraform SHALL accept the module at that floor; the single `required_version` constraint serves both and no OpenTofu-only construct is used.

#### Scenario: Older OpenTofu or Terraform
- **WHEN** the module is initialised with OpenTofu or Terraform older than 1.11.0
- **THEN** initialisation fails on the `required_version` constraint

#### Scenario: Provider constraint
- **WHEN** the module is initialised
- **THEN** the `scaleway/scaleway` provider is selected within `~> 2.89`

#### Scenario: Terraform consumer
- **WHEN** the module and each example under `examples/` are initialised with `terraform init -backend=false` and checked with `terraform validate` on Terraform 1.11.0 or later
- **THEN** validation succeeds, exactly as with OpenTofu

### Requirement: No provider or backend configuration
The module SHALL NOT contain a `provider` block or a `backend` block; the caller configures the Scaleway provider (credentials, default zone, default project). Only the examples and the integration fixture declare a provider, each in its own `providers.tf`.

#### Scenario: Caller owns the provider
- **WHEN** a caller uses the module
- **THEN** the Scaleway provider configuration comes from the caller, and the module only declares `required_providers`

### Requirement: Required and optional inputs
The module SHALL expose 15 input variables, of which exactly `name`, `redis_version`, `node_type`, `admin_user` and `admin_user_password` are required; every other input has a default.

#### Scenario: Only required inputs set
- **WHEN** the caller sets `name`, `redis_version`, `node_type`, `admin_user`, `admin_user_password` and `private_network`
- **THEN** the inputs are accepted and a standalone TLS-enabled cluster on that private network is planned

#### Scenario: Missing required input
- **WHEN** the caller omits `admin_user_password`
- **THEN** the configuration is rejected because the variable has no value

### Requirement: Input defaults
The optional inputs SHALL default to `null`, `false`, `true`, `1`, or an empty list or map as listed in the scenarios.

#### Scenario: Secure defaults
- **WHEN** the caller sets only the required inputs
- **THEN** `tls_enabled` is `true`, `cluster_size` is `1`, `public_endpoint` is `false` and `allow_public_access` is `false`

#### Scenario: Other defaults
- **WHEN** the caller sets only the required inputs
- **THEN** `project_id`, `zone` and `private_network` are `null`, `tags` is `[]` and `settings` and `acl_rules` are `{}`

### Requirement: Input types
Each input SHALL have a declared type: `string` for `project_id`, `zone`, `name`, `redis_version`, `node_type`; `number` for `cluster_size`; `bool` for `tls_enabled`, `public_endpoint` and `allow_public_access`; `list(string)` for `tags`; `map(string)` for `settings`; objects or maps of objects for `admin_user`, `private_network` and `acl_rules`. No input is typed `any`.

#### Scenario: Map-typed tags
- **WHEN** the caller passes a map to `tags`
- **THEN** the configuration is rejected with a type error

#### Scenario: Wrong type
- **WHEN** the caller passes a non-numeric value to `cluster_size`
- **THEN** the configuration is rejected with a type error

### Requirement: Project and zone validation
`project_id`, when set, SHALL be a lowercase hexadecimal UUID. `zone`, when set, SHALL be one of the zones where Redis is offered: `fr-par-1`, `fr-par-2`, `nl-ams-1`, `nl-ams-2`, `pl-waw-1`, `pl-waw-2` (the `-3` zones answer "unknown service" to the Redis API).

#### Scenario: Invalid project ID
- **WHEN** `project_id = "1234"`
- **THEN** the plan is rejected with "Project ID must be a valid UUID format."

#### Scenario: Region instead of zone
- **WHEN** `zone = "fr-par"`
- **THEN** the plan is rejected with "Zone must be one of: fr-par-1, fr-par-2, nl-ams-1, nl-ams-2, pl-waw-1, pl-waw-2 (the zones where Redis is offered)."

#### Scenario: Zone without Redis
- **WHEN** `zone = "fr-par-3"`
- **THEN** the plan is rejected with the same message

#### Scenario: No project or zone input
- **WHEN** `project_id` and `zone` are `null`
- **THEN** the plan succeeds and the provider default project and zone apply

### Requirement: Write-only ephemeral admin password
The admin password SHALL be the input `admin_user_password`, declared `sensitive` and `ephemeral` with no default, sent only through the write-only `password_wo` argument with `password_wo_version = admin_user.password_version` (default `1`). The `password` argument is never used and no password is stored in state or in the plan file.

#### Scenario: Write-only admin password
- **WHEN** `admin_user = { name = "admin" }` and `admin_user_password` are set
- **THEN** the cluster receives the value through `password_wo` with `password_wo_version = 1` and no `password`

#### Scenario: Changing the password
- **WHEN** the caller sets a new `admin_user_password` and increments `admin_user.password_version`
- **THEN** the new password is applied to the cluster in place

#### Scenario: Ephemeral source
- **WHEN** the password comes from an ephemeral source
- **THEN** the plan succeeds and the value appears neither in state nor in the plan file

### Requirement: Password complexity
`admin_user_password` SHALL be 8 to 128 characters long and contain at least one uppercase letter, one lowercase letter, one digit and one special character from `!@#$%^&*()_+-=[]{}|;:,.<>?`.

#### Scenario: Password too short
- **WHEN** `admin_user_password = "Ab1!"`
- **THEN** the plan is rejected with "Password must be 8-128 characters with at least one uppercase, lowercase, digit, and special character."

#### Scenario: Password without a digit
- **WHEN** `admin_user_password = "Password!!"`
- **THEN** the plan is rejected with the same message

### Requirement: Outputs
The module SHALL expose 8 outputs: `project_id`, `cluster_id`, `cluster_zone`, `cluster_certificate`, `public_endpoint`, `private_endpoint`, `connection_host` and `connection_port`. Password-bearing outputs, the provider `connection_string` and input echoes do not exist; every output has a `description`.

#### Scenario: Output set
- **WHEN** the module is applied
- **THEN** the 8 outputs are available and no output contains a password

#### Scenario: Project of the cluster
- **WHEN** the module is applied with `project_id = null`
- **THEN** `project_id` is the project the provider default selected

### Requirement: No sensitive output
No output SHALL be marked `sensitive`: `cluster_certificate` is the public TLS certificate of the cluster (the provider documents it as such), and no output carries a secret.

#### Scenario: Certificate output
- **WHEN** the outputs are displayed by `tofu output`
- **THEN** `cluster_certificate` is shown in clear and no output contains the password

### Requirement: What lands in state
No password SHALL land in state or in the plan file. `SECURITY.md` SHALL list what lands in state (cluster attributes, ACL and endpoint addresses, `password_wo_version`, the public certificate). The state's `connection_string` carries no user information.

#### Scenario: State inspection
- **WHEN** the state is read after apply with a password supplied
- **THEN** it contains `password_wo_version` and no password value

### Requirement: Unit test suite
`tests/main.tftest.hcl` SHALL use `mock_provider "scaleway"` and `command = plan`, needing no credentials, and SHALL contain one `expect_failures` run per validation block and per precondition and one run per `check`.

#### Scenario: Unit suite without credentials
- **WHEN** `tofu test` runs with no Scaleway credentials
- **THEN** it passes using the mock provider

### Requirement: CI validation
CI SHALL run `tofu test` on every pipeline in `validate:opentofu` (GitLab) and `validate-opentofu` (GitHub), both required by the release, and SHALL also run `validate:examples` (`tofu init -backend=false` and `tofu validate` in every `examples/*` directory) and `security:trivy` (`trivy config` and `trivy fs`, `.trivyignore.yaml` for justified exceptions, version equal to the `mise.toml` pin); the GitLab release job lists them in `needs:` and the GitHub workflows mirror them.

#### Scenario: Release with a failing scan
- **WHEN** `security:trivy` fails in the tag pipeline
- **THEN** the release job does not run

#### Scenario: Release with a failing unit test
- **WHEN** `tofu test` fails in the tag pipeline
- **THEN** the release job does not run

### Requirement: Integration fixture
`tests/integration/` SHALL hold a runnable root configuration using the module (`source = "../.."`, provider block in `providers.tf`) and `run.sh`, which applies it, asserts the server state with the `scw` CLI, requires `plan -detailed-exitcode` to exit 0, always destroys (also on failure) and then lists the resources named with the run prefix `tfmod-redis-it-<suffix>` (the suffix is the CI pipeline ID or the epoch), without deleting any. A failed destroy fails the run and prints that listing.

#### Scenario: Second plan not empty
- **WHEN** the second plan shows a change
- **THEN** `run.sh` fails, still destroys, and prints the diff without secret values

#### Scenario: Failure after apply
- **WHEN** an assertion fails after the apply, or the run is interrupted
- **THEN** the `trap` (EXIT, with INT and TERM exiting 130 and 143) destroys the resources before `run.sh` exits non-zero, never with PASS

#### Scenario: Secret sentinel
- **WHEN** the fixture plans and applies with a random generated password
- **THEN** the password appears in none of the plan JSON, the plan file and the raw state, and in no log or argument list

### Requirement: Integration entry points
`run.sh` SHALL have modes `owner` (`SCW_ACCESS_KEY`, `SCW_SECRET_KEY`) and `least` (`SCW_ACCESS_KEY_LEAST`, `SCW_SECRET_KEY_LEAST`). `mise run test-integration` SHALL run it, and the CI job `test:integration:scaleway` SHALL run it on release tags and schedules only when the Scaleway CI variables are set, one run at a time (`resource_group: scaleway-sandbox`). `TESTING.md` documents the unit and integration suites; `SECURITY.md` lists the permission sets of the least-privilege run.

#### Scenario: Least-privilege keys unset
- **WHEN** `SCW_ACCESS_KEY_LEAST` or `SCW_SECRET_KEY_LEAST` is unset
- **THEN** the `least` mode prints `SKIPPED` and does not fail

#### Scenario: CI variables absent
- **WHEN** `SCW_ACCESS_KEY`, `SCW_SECRET_KEY` or `SCW_DEFAULT_PROJECT_ID` is not set
- **THEN** `test:integration:scaleway` does not run

### Requirement: Examples
`examples/minimal` and `examples/complete` SHALL each hold `versions.tf`, `providers.tf` (the only place of the provider block), `main.tf` and `outputs.tf`. `examples/complete` SHALL be applied against a real account before a release. The integration fixture, being a runnable root, is validated like an example.

#### Scenario: Provider block in main.tf
- **WHEN** an example declares `provider "scaleway"` in `main.tf`
- **THEN** it is moved to `providers.tf`

### Requirement: Compatibility table
The README SHALL carry a compatibility table (module version, OpenTofu, Terraform, provider, examples applied) recording which fixture mode and examples were applied, on which versions and on which date.

#### Scenario: Release without a record
- **WHEN** a release is cut
- **THEN** its row states what was applied, on which versions, and when
