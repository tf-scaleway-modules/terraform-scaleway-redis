## Why

Teams need one reviewed, secure-by-default way to run a Scaleway Managed Database for Redis cluster, next to `scaleway-rdb`. Hand-written `scaleway_redis_cluster` code tends to ship TLS off, a public endpoint open to `0.0.0.0/0`, and the admin password in state.

## What Changes

First release, semver **major 1.0.0** (initial release, `terraform-versioning`); nothing existing changes.

- One `scaleway_redis_cluster.this`: `version`, `node_type`, `cluster_size` (1 standalone, 2 HA, >= 3 cluster mode), `settings`, `tags`, `zone`, `project_id`.
- TLS on by default (`tls_enabled = true`); disabling it is allowed but warned by a check.
- Admin user: `admin_user` (`name`, `password_version`) plus `admin_user_password`, sensitive and ephemeral, sent only through `password_wo` / `password_wo_version`, no default.
- Private network first: `private_network` (`pn_id`, optional static `service_ips`, otherwise IPAM). Public exposure is an explicit opt-in: `public_endpoint = true` (default `false`) needs no private network and at least one `acl_rules` entry; a private network with `public_endpoint = true`, or neither, is rejected (provider conflict). `tls_enabled = false` is only allowed with a private network. Tags must be `key=value`. `0.0.0.0/0` needs `allow_public_access = true`, as in `scaleway-rdb`.
- Outputs: `project_id`, `cluster_id`, `cluster_zone`, `cluster_certificate` (the public TLS certificate, not sensitive), `public_endpoint`, `private_endpoint`, `connection_host`, `connection_port`.
- Guards on replacement-forcing inputs (`cluster_size`, `tls_enabled`) are documentation and input descriptions only: the provider plan already shows `forces replacement`; a module cannot read prior state to block it (see design).
- Testing: unit suite (`tofu test`, mock provider) run in CI; a real integration fixture `tests/integration/` with `run.sh` (owner and least-privilege modes), `mise run test-integration`, CI job `test:integration:scaleway`, `TESTING.md`; examples with a `providers.tf`; a README compatibility table filled after the real-account runs.
- Repository kit copied from `scaleway-rdb` (CI, pre-commit, mise, skills, `.cliff.toml`, `SECURITY.md`, `AGENTS.md`).
- State: no password. State holds the cluster attributes, ACL and endpoint addresses, `password_wo_version` and the public certificate (see design).

## Capabilities

### New Capabilities

- `module-contract`: tool and provider floors, no provider/backend block, input and output contract, defaults, project and zone validation, write-only ephemeral admin password and its complexity, sensitive outputs.
- `cluster`: the single Redis cluster, name/version/node type/size validation, TLS default, settings, tags, admin user pairing, replacement behaviour of `cluster_size` and `tls_enabled`, TLS warning check.
- `network-access`: private network attachment (static IPs or IPAM), ACL rules, public endpoint rules, public-access guard, wide-range and public-endpoint warnings, endpoint outputs.

### Modified Capabilities

None.

## Impact

- New HCL in the repo root (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `checks.tf`), `tests/main.tftest.hcl`, `examples/minimal`, `examples/complete`, README.
- Depends on provider `scaleway/scaleway ~> 2.89` and OpenTofu/Terraform >= 1.11.0.
- A real-account test (Phase C, smallest node `RED1-MICRO`, fr-par) creates and destroys billable resources; estimate in the tasks.
- Standards applied: `quality-simplicity`, `quality-efficiency`, `quality-security`, `quality-production-readiness`, `terraform-providers`, `terraform-security`, `terraform-versioning`.
