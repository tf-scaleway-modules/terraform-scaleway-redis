## 1. Module code

- [x] 1.1 `versions.tf`: `required_version = ">= 1.11.0"`, provider `scaleway/scaleway` `~> 2.89`, no `provider`/`backend` block
- [x] 1.2 `variables.tf`: the 15 inputs of the `module-contract` spec, grouped by theme, every `description` and `type`, every variable-level validation with the messages of the specs, `admin_user_password` `sensitive` + `ephemeral`, no default
- [x] 1.3 `main.tf`: `scaleway_redis_cluster.this` with `password_wo`/`password_wo_version`, `dynamic "private_network"`, `dynamic "acl"` keyed by `acl_rules`, `tls_enabled` and `cluster_size` always sent, the six preconditions of the design
- [x] 1.4 `checks.tf`: `acl_wide_ranges`, `tls_disabled`, `cluster_mode_ip_headroom`
- [x] 1.5 `outputs.tf`: the 8 outputs (`cluster_certificate` not sensitive, endpoints `null` when absent, `one()`/`try()` on the provider sets)
- [x] 1.6 Add `# DEVIATION(terraform-security)` where `cluster_size`/`tls_enabled` are documented as unguarded replacement, and in the README Replacement section

## 2. Unit tests (`tests/main.tftest.hcl`, mock provider)

- [x] 2.1 Happy paths: minimal private (IPAM), public endpoint (one ACL rule), private IPAM, private static IPs, HA (`cluster_size = 2`), cluster mode, project/zone passthrough, `password_wo`/`password_wo_version` sent, TLS default true
- [x] 2.2 One `expect_failures` run per variable validation (project_id, zone, name, version, node_type, cluster_size 0 and 2.5, admin_user name, password complexity, pn_id, service_ips CIDR, acl ip CIDR) and per precondition (neither private nor public, private with `public_endpoint`, public without ACL, ACL without `public_endpoint`, `0.0.0.0/0` without opt-in, `service_ips` shorter than `cluster_size`, `tls_enabled = false` on a public endpoint, tag without `=`), each with its scenario
- [x] 2.3 One run per check (`acl_wide_ranges`, `tls_disabled`, `cluster_mode_ip_headroom`) asserting the warning and one run where it stays silent
- [x] 2.4 Output runs: private-only cluster and public cluster endpoint outputs, `connection_host`/`connection_port`, certificate output

## 3. Examples

- [x] 3.1 `examples/minimal`: `versions.tf`, `providers.tf`, `main.tf`, `outputs.tf`; private network, IPAM, standalone, password from a sensitive variable without default; the provider block lives in `providers.tf` only
- [x] 3.2 `examples/complete`: `versions.tf`, `providers.tf`, `main.tf`, `outputs.tf`; public endpoint with ACL rules (no `0.0.0.0/0`), `settings`, tags including `purpose=module-test`, standalone `RED1-MICRO`, names prefixed `tfmod-redis-it`; local state gitignored

## 3b. Integration fixture and CI (A1, A2, A3)

- [x] 3b.1 `tests/integration/`: `main.tf` (with its variables), `versions.tf` (empty `backend "local"`), `providers.tf`, `outputs.tf` (`source = "../.."`, VPC private network + standalone `RED1-MICRO`, private IPAM, TLS on, names `tfmod-redis-it-<suffix>`, tag `purpose=module-test`, password from a sensitive variable)
- [x] 3b.2 `tests/integration/run.sh` (bash, `set -euo pipefail`, `trap cleanup EXIT INT TERM` that always destroys; unique suffix `tfmod-redis-it-<pipeline id or epoch>`; random 24+ character password through `TF_VAR_*`; credentials never in argv or logs; S1 sentinel grep over plan JSON, plan file and raw state; a failed destroy fails the run and prints the listing; the leftover check only lists): modes `owner` and `least` (`SKIPPED` when `SCW_ACCESS_KEY_LEAST`/`SCW_SECRET_KEY_LEAST` are unset); plan, apply, `scw redis cluster get -o json` assertions, password absent from every artifact, no userinfo in the state's `connection_string`, empty second plan (`-detailed-exitcode` 0), destroy, empty leftover listing
- [x] 3b.3 `mise.toml` `[tasks.test-integration]` (owner, then least when set, as in `gitlab-management`); `scw` pinned in `mise.toml` if available through mise
- [x] 3b.4 `.gitlab/integration.yml` job `test:integration:scaleway` (`timeout: 45m`, `when: never` unless `SCW_ACCESS_KEY`, `SCW_SECRET_KEY`, `SCW_DEFAULT_PROJECT_ID` are set; release tags and schedules; `resource_group: scaleway-sandbox`; tofu and `scw` downloaded with checksum verification); include it from `.gitlab-ci.yml`; add the job to `create:release` `needs:`. The protected masked CI variables are not created by this change
- [x] 3b.5 CI unit suite: add `tofu test` to `validate:opentofu` in `.gitlab/release.yml` and to the `validate-opentofu` job in `.github/workflows/ci.yml` and `release.yml`
- [x] 3b.5b CI completeness (A7): `validate:examples` and `security:trivy` in `.gitlab/release.yml` (trivy tag from `TRIVY_VERSION` in `.gitlab/global.yml`, equal to the `mise.toml` pin; both added to `create:release` `needs:`), mirrored in `.github/workflows/ci.yml` and `release.yml` (`validate-examples`, `security-trivy`); `trivy` pinned exactly in `mise.toml`, `mise run scan`, `.trivyignore.yaml` (justified entries only); trivy findings fixed or justified
- [x] 3b.6 `TESTING.md`: format/lint/validate commands, the unit suite, the integration suite (modes, sandbox variables, running locally, cost, leftover cleanup)
- [x] 3b.7 `SECURITY.md`: least-privilege permission sets for the `least` run (it prints SKIPPED; no IAM key is created), confirmed against the IAM permission set list in Phase C

## 4. Documentation

- [x] 4.1 `README.md` structured like `scaleway-rdb` (intro, features, usage, compatibility matrix, Replacement section for `cluster_size`/`tls_enabled`, what lands in state, terraform-docs `BEGIN_TF_DOCS`/`END_TF_DOCS` block generated by `pre-commit`)
- [x] 4.2 `SECURITY.md` matches the final state contents
- [x] 4.3 README compatibility table (Module, OpenTofu, Terraform, Provider, Examples applied), "not yet applied" until Phase C fills it

## 5. Validation (no task is done while these fail)

- [x] 5.1 `tofu fmt -recursive`
- [x] 5.2 `tofu init -backend=false && tofu validate` in the root and each example, then the same with `terraform`
- [x] 5.3 `tflint --recursive`
- [x] 5.4 `tofu test`; `bash -n tests/integration/run.sh` and `shellcheck` if available; `tofu init -backend=false && tofu validate` in `tests/integration` too
- [x] 5.5 `pre-commit run -a` (terraform-docs README regeneration)
- [x] 5.6 `mise run spec-validate`

## 6. Real-account tests (Phase C, only when the user approves; fr-par-1, local state, credentials from `mise.local.toml`)

Estimated cost under EUR 0.20 in total and 30 to 50 minutes: two standalone `RED1-MICRO` clusters, one after the other (fixture, then `examples/complete`), billed hourly, each taking several minutes to become ready; the VPC and private network are free. Prefix `tfmod-redis-it`, tag `purpose=module-test`.

- [x] 6.1 `MODE=owner tests/integration/run.sh` (via `mise run test-integration`): apply, server-side assertions, empty second plan, destroy, zero leftovers. The `least` run is `SKIPPED` unless the least-privilege keys are provided
- [x] 6.2 `examples/complete`: `tofu apply`, `tofu plan -detailed-exitcode` exits 0, cluster `ready` via `scw redis cluster get`, certificate non-empty, password absent from `terraform.tfstate`; `tofu destroy` always, also after a failure
- [x] 6.3 `scw redis cluster list` and `scw vpc private-network list` show no `tfmod-redis-it` leftover
- [x] 6.4 Fill the README compatibility table (OpenTofu, Terraform, provider versions, date, what was applied)

## 7. Release

- [x] 7.1 Commit subject (reads as the CHANGELOG line): "Create a Scaleway Redis cluster with a write-only admin password, TLS and a private network or ACL-guarded public endpoint"; no CHANGELOG.md edit (generated at release by git-cliff, `mise run changelog`); first tag `v1.0.0`
