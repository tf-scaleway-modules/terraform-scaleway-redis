## Context

New module, mirror of the architecture of `scaleway-rdb` (one resource named `this`, `variables.tf` as the whole input contract, preconditions on the resource, `checks.tf` for warnings, mock-provider unit tests, two examples). Standards applied: `quality-simplicity`, `quality-efficiency`, `quality-security`, `quality-production-readiness`, `terraform-providers` (`~>` floor), `terraform-security` (write-only secrets, network defaults, `check` for risky-but-legal), `terraform-versioning` (initial 1.0.0).

## Goals / Non-Goals

**Goals:** a secure-by-default cluster (TLS on, private network first, public endpoint opt-in with ACL, no password in state), a small input surface, an empty second plan.

**Non-Goals:** several private networks on a standalone cluster (the provider allows it; the module takes one, which also fits cluster mode, where only one is allowed), a public endpoint next to a private network (the provider's `acl` conflicts with `private_network`, so it is not reachable through this resource), Redis users beyond the admin user (none exist in the provider), the sensitive `connection_string` attribute (carries no password with `password_wo`; callers build the URI from `connection_host`, `connection_port` and `admin_user.name`).

## Decisions

### Resource and arguments (provider `scaleway/scaleway`, floor `~> 2.89`)

Verified against the provider source at v2.69.0, v2.89.0 and v2.93.0 (latest, 2026-11-20): every argument below is in the schema at v2.69.0 and v2.89.0.

| Resource | Arguments used | Introduced |
|---|---|---|
| `scaleway_redis_cluster.this` | `name`, `version`, `node_type`, `user_name`, `cluster_size`, `tls_enabled`, `settings`, `tags`, `zone`, `project_id`, `acl {ip, description}`, `private_network {id, service_ips}` | all present at v2.69.0 |
| same | `password_wo`, `password_wo_version` | **2.69.0** (commit "feat(redis): add cluster password_wo", 2026-01-26, first in v2.69.0; v2.68.0 lacks it) |
| same, read-only | `id`, `certificate`, `public_network {id, ips, port}`, `private_network {endpoint_id, ips, port, zone}`, `project_id` | all present at the floor |

Floor decision: `~> 2.89`, not `~> 2.93`. The only requirement is `password_wo` (2.69.0); `~> 2.89` equals the floor of `scaleway-rdb`, so a root module using both modules gets one consistent constraint, and no consumer is forced to move to 2.93 for nothing. Both are `~> 2.x`, so the ceiling is the same. 2.93.0 is the version exercised in the real-account test.

### Inputs (15)

`project_id`, `zone`, `name` (required), `redis_version` (required; named so because `version` is a reserved module argument and cannot be a variable name), `node_type` (required), `cluster_size` (default `1`), `tls_enabled` (default `true`), `admin_user` (required object `name`, `password_version` default `1`, the `scaleway-rdb` shape, C3), `admin_user_password` (required, sensitive, ephemeral, no default), `private_network` (default `null`, object `pn_id` + product attribute `service_ips`, the `scaleway-rdb` shape, C1: adding attributes later is non-breaking), `public_endpoint` (default `false`, C2), `acl_rules` (default `{}`), `allow_public_access` (default `false`), `settings` (default `{}`), `tags` (default `[]`). Redis has no further users in the provider (the first user only), so there is no `users`/`user_passwords` (C3).

- `admin_user` is required (the provider requires `user_name`) and `admin_user_password` has no default: a missing password fails at plan time instead of creating an unreachable cluster.
- `private_network = { pn_id, service_ips = optional(list(string)) }`: `service_ips = null` means IPAM (the provider assigns the addresses; `service_ips` is optional+computed, so nothing is sent and nothing diffs). A static list is CIDRs, one per node at least; in cluster mode the list cannot be extended later, so a check warns when it has no spare address.
- `cluster_size` default `1` is sent explicitly: the argument is optional+computed, an explicit value avoids drift. Validation: whole number >= 1 (1 standalone, 2 HA, >= 3 cluster mode).
- `tls_enabled` default `true` is a **secure default that differs from the provider default (`false`)**; it is sent explicitly.
- `name` is required (the provider generates one otherwise, which breaks naming conventions and the leftover search of the real test). `tags` stay plain strings, by convention `key=value`; `tags` is a list in the provider, so no ordering diff as long as the caller keeps its order.

### Validations (variable-level, each with a scenario in the specs)

`project_id` UUID; `zone` in the six zones where Redis is offered (`fr-par-1/2`, `nl-ams-1/2`, `pl-waw-1/2`; verified with `scw redis node-type list zone=<z>`: the `-3` zones answer "unknown service"); `name` pattern; `redis_version` is `x.y.z`; `node_type` starts with `RED1-`; `cluster_size` integer >= 1; `admin_user.name` pattern; `admin_user_password` complexity (8-128 characters, upper, lower, digit, special; same rule and message as `scaleway-rdb`, the Scaleway console rule for managed databases, confirmed by the real test); `private_network.pn_id` UUID or `<region>/<uuid>` (C1: the provider compares the id without its locality, `DiffSuppressFunc` with `locality.ExpandID` in `cluster.go`, so both forms read back unchanged; found by the first real run, where `scaleway_vpc_private_network.id` is regional); each `service_ips` entry CIDR; each `acl_rules[*].ip` CIDR (IPv4 only, the API rejects IPv6); each `tags` entry `key=value` (C5).

### Preconditions on `scaleway_redis_cluster.this`

Public exposure is an explicit opt-in (C2).

1. `private_network != null || public_endpoint`: otherwise "attach a private network or set public_endpoint = true".
2. `!(private_network != null && public_endpoint)`: provider conflict (`acl` `ConflictsWith` `private_network`, verified in the v2.93.0 source, `internal/services/redis/cluster.go`; the module cannot give a cluster a private network and a public endpoint at once).
3. `public_endpoint` requires at least one `acl_rules` entry; `acl_rules` without `public_endpoint` is rejected (the ACL only applies to the public endpoint).
4. `0.0.0.0/0` in `acl_rules` requires `allow_public_access = true`.
5. `private_network.service_ips`, when set, has at least `cluster_size` entries.
6. `tls_enabled = false` requires a private network (plaintext Redis is never exposed publicly; adopted from the security review); the `tls_disabled` check still warns.

### Checks (`checks.tf`, warnings)

- `acl_wide_ranges`: an ACL rule with a prefix shorter than /8 (other than `0.0.0.0/0`) unless `allow_public_access`.
- `tls_disabled`: `tls_enabled = false`.
- `cluster_mode_ip_headroom`: cluster mode (`cluster_size >= 3`) with static `service_ips` and no spare address, so the cluster cannot grow later.

### Replacement behaviour and the guard

Verified in provider source (`customizeDiffMigrateClusterSize`, `tls_enabled` `ForceNew`): `tls_enabled` changes replace the cluster; `cluster_size` changes replace it when going from 1 to anything else or to a smaller size, and migrate in place when growing from >= 2. All data is lost on replacement. A module cannot read the prior state in a `validation`, `precondition` or `check`, so it cannot refuse a replacement on its own. The guard is therefore: (1) `tls_enabled` and `cluster_size` descriptions and a README "Replacement" section state the rules; (2) the provider plan prints `forces replacement`, to be reviewed; (3) callers protect production with a plan-time policy or `-replace`-free pipelines. A `prevent_destroy` driven by a variable is impossible in HCL (the argument must be literal). `DEVIATION(terraform-security)`: no in-module hard block for replacement; reason above; revisit when OpenTofu/Terraform expose prior values to preconditions.

### What lands in state

Cluster attributes (name, version, node type, size, tls flag, settings, tags, zone, project), ACL rules, endpoint IDs/IPs/ports, `password_wo_version`, the public TLS certificate (`certificate`, exposed as the non-sensitive output `cluster_certificate`). **No password**: `password_wo` is write-only and `admin_user_password` is ephemeral, so it is in neither state nor plan. Schema evidence (S4, provider tag v2.93.0, `grep WriteOnly internal/services/redis/*.go`): `password_wo` is the only write-only argument of the redis service and the resource has no other secret argument. With `password_wo` the provider does not set `password` and builds `connection_string` without userinfo (`redisConnectionString`, `types.go`), so no secret reaches state. The integration run proves it with a random sentinel grep over the plan JSON, the plan file and the raw state (S1). `SECURITY.md` lists this.

### Perpetual diff

No second plan diff expected: `cluster_size` and `tls_enabled` sent explicitly; `node_type` is case-insensitive in the provider; `private_network.id` accepts the plain UUID (provider suppresses the zone prefix); `service_ips` is `null` for IPAM so the computed value is kept; `settings` are sent as given, no module default (a server-side default is only read back for the keys the caller set; confirmed by the empty second plan in the real test, otherwise the finding is reported and the design amended). `acl_rules` use a `dynamic "acl"` keyed by the map key; the provider stores ACL as a set, so order is irrelevant.

### Migration

First release: no state to migrate, no `moved` blocks. Upgrade notes are not needed.

### Outputs (8)

`project_id`, `cluster_id` (`{zone}/{uuid}`), `cluster_zone`, `cluster_certificate` (not sensitive: the provider documents it as the public TLS certificate of the cluster, C4; empty string when TLS is off), `public_endpoint` (`{ ips, port }` or `null`), `private_endpoint` (`{ ips, port, endpoint_id }` or `null`), `connection_host` (first IP of the private endpoint, else of the public one, else `null`), `connection_port`. No password, no connection string, no input echo.

### Testing and CI (`terraform-testing`, `terraform-repo-gitlab-ci`, `terraform-providers`)

Reference: `gitlab-management` (`tests/integration/run.sh`, `.gitlab/integration.yml`, `mise.toml` `[tasks.test-integration]`, `TESTING.md`). No `DEVIATION(terraform-testing)` is needed or recorded: the integration fixture exists. The only deviation of this change is the `terraform-security` one above.

- **CI completeness (A7):** `.gitlab/release.yml` gets `validate:examples` (`tofu init -backend=false && tofu validate` in every `examples/*`, the fixture included) and `security:trivy` (`trivy config` and `trivy fs` with `.trivyignore.yaml`, image tag equal to the `trivy` pin of `mise.toml`, `TRIVY_VERSION` in `.gitlab/global.yml`), and both join `create:release` `needs:` with `test:integration:scaleway`. `.github/workflows/ci.yml` and `release.yml` mirror them (`validate-examples`, `security-trivy`, `tofu test` in `validate-opentofu`). `mise.toml` pins `trivy`; `mise run scan` runs the same trivy commands. Every trivy finding is fixed or justified in `.trivyignore.yaml`.
- **Unit suite:** `tests/main.tftest.hcl`, `mock_provider "scaleway"`, `command = plan`. In CI, `tofu test` runs in `validate:opentofu` (`.gitlab/release.yml`, as in `gitlab-management`; the job is already in the release `needs:`) and in the `validate-opentofu` job of `.github/workflows/ci.yml` and `release.yml` (already in their `needs`). Terraform stays on `validate`, per `terraform-repo-gitlab-ci`.
- **Integration fixture:** `tests/integration/` holds a runnable root (`main.tf` with its variables, `versions.tf` with an empty `backend "local"` block fed by `run.sh`, `providers.tf`, `outputs.tf`, `module "redis" { source = "../.." }`) and `run.sh` (`set -euo pipefail`, `trap cleanup EXIT INT TERM` that always destroys, local state in a temp dir, generated password (random, 24+ characters) passed through `TF_VAR_*`, never in argv; `scw` reads its credentials from the environment, S5). Modes: `owner` (`SCW_ACCESS_KEY`, `SCW_SECRET_KEY`, `SCW_DEFAULT_PROJECT_ID`) and `least` (`SCW_ACCESS_KEY_LEAST`, `SCW_SECRET_KEY_LEAST`; prints `SKIPPED` when unset). No `upgrade` mode: v1.0.0 has no earlier state. Flow: unique suffix `tfmod-redis-it-<CI_PIPELINE_ID or epoch>` (S3), plan, apply, server-side assertions with `scw redis cluster get -o json` (status `ready`, version, node type, `cluster_size`, TLS on, tags, a private endpoint and no public one, certificate non-empty) and the password absent from the plan JSON, the plan file and the raw state (`tofu show -json`, `tofu state pull`, `grep -qF -f <(printf '%s' "$SENTINEL")`, nothing printed, `set +x`, S1), the state's `connection_string` carrying no userinfo, empty second plan (`-detailed-exitcode` is 0), destroy, then the leftover check, which only lists by the run's prefix and never deletes (`scw redis cluster list`, `scw vpc private-network list`, S2). A failed destroy fails the run and prints that listing; the CI job `timeout` is 45 minutes, well above create plus destroy. The fixture is the lean scenario: standalone `RED1-MICRO`, TLS on, private network with IPAM.
- **`examples/complete`** is the broad scenario, applied before the release: public endpoint with ACL rules, settings and tags, standalone `RED1-MICRO`, so the public path and `settings` are applied for real too. HA, cluster mode and static `service_ips` are covered by the unit suite only (cost); the README states it.
- **Tasks and CI wiring:** `mise run test-integration` (runs owner, then least when set); `.gitlab/integration.yml` with job `test:integration:scaleway` (`rules`: `when: never` unless `SCW_ACCESS_KEY`, `SCW_SECRET_KEY` and `SCW_DEFAULT_PROJECT_ID` are set, protected masked CI variables created by the maintainers, not by this change; runs on release tags, schedules and changes to `*.tf`/`tests/**`; `resource_group: scaleway-sandbox`; tofu downloaded with SHA256SUMS verification; `scw` CLI installed with a pinned version and checksum), included from `.gitlab-ci.yml` and added to the release `needs:`. `TESTING.md` describes both suites, the sandbox variables and the cost. `SECURITY.md` lists the least-privilege permission sets (expected: Redis and Private Networks/VPC; exact names confirmed against the IAM permission set list in Phase C, not guessed here). The `least` mode prints `SKIPPED`: no `*_LEAST` keys exist and none is created (S6).
- **Examples:** each of `examples/minimal` and `examples/complete` has `versions.tf`, `providers.tf` (the only provider block, `terraform-providers`), `main.tf`, `outputs.tf`.
- **README compatibility table:** columns Module, OpenTofu, Terraform, Provider, Examples applied, in the layout of `gitlab-management`. Phase C fills it with the versions and date of the fixture owner run and the `examples/complete` apply; until then the row states "not yet applied".

## Risks / Trade-offs

- [Replacement by a size/TLS change loses data] -> documented and visible in the plan; deviation recorded above.
- [Password rule differs on the Scaleway side] -> the real test applies a compliant password; a divergence is reported and the validation corrected.
- [Public endpoint with a single `/32` ACL is still exposed to that IP] -> private network is the default path; the public endpoint is an explicit opt-in with a mandatory ACL.
- [Real-account test costs money] -> `RED1-MICRO`, standalone, destroyed in the same session.
