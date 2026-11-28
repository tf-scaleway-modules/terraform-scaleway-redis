# Security

## Reporting a vulnerability

Do not open a public issue. Report it privately through
[GitHub private vulnerability reporting](https://github.com/tf-scaleway-modules/terraform-scaleway-redis/security/advisories/new).
See the [organization security policy](https://github.com/tf-scaleway-modules/.github/blob/main/SECURITY.md)
for scope and response times.

## What lands in state

| Item | In state | In plan file | Mitigation |
|------|----------|--------------|------------|
| `admin_user_password` | No (write-only `password_wo`) | No (ephemeral input) | Bump `admin_user.password_version` to rotate; the integration run greps a random password in the plan file, plan JSON and raw state |
| `admin_user.password_version` | Yes (a number, not secret) | Yes | None needed |
| `connection_string` (provider attribute) | Yes, without user information with `password_wo`; not exposed by the module | Yes | None needed |
| `cluster_certificate` output | Yes (the public TLS certificate of the cluster, not secret, not sensitive) | Yes | None needed |
| `acl_rules`, endpoint IPs | Yes (network addresses, not secret) | Yes | None needed |

The redis resource has no other secret argument: `password_wo` is the only write-only argument of the service in provider v2.93.0 (`grep WriteOnly internal/services/redis/*.go`).

A saved plan file may contain write-only values for some Scaleway resources (provider-private data); for the redis cluster it does not (checked by the integration run), but treat plan files as secrets and never persist or upload them. State and plan JSON stay clean.

State must be stored encrypted with restricted access. `*.tfstate*`, `*.tfvars` and plan files must never be committed.

## Network exposure

A cluster is private (`private_network`) or public (`public_endpoint = true`), never both. A public endpoint needs
at least one ACL rule and TLS. An ACL rule `0.0.0.0/0` is rejected unless `allow_public_access = true`. Other very
wide IPv4 ranges (prefix shorter than /8, such as `0.0.0.0/1`) only raise the `acl_wide_ranges` plan-time warning:
review it in the plan output. Prefer a private network. TLS is on by default; `tls_enabled = false` is only allowed
with a private network and raises the `tls_disabled` warning.

## Least privilege for the integration test

The `least` mode of `tests/integration/run.sh` uses keys limited to what the fixture touches: IAM permission sets
`RedisFullAccess` and `PrivateNetworksFullAccess`, both scoped to the sandbox project (names verified with
`scw iam permission-set list` on 2026-11-28). Until the least-privilege keys exist the mode prints `SKIPPED`. The CI keys (`SCW_*` and `SCW_*_LEAST`) are secrets of the GitHub environment `scaleway-sandbox` (restricted to `main` and `v*` tags), which only the `integration` workflow declares, and to the sandbox project, rotated
at least yearly, and never printed or passed on a command line.
