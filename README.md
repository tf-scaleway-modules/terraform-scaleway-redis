<p align="center">
  <img src="https://raw.githubusercontent.com/tf-scaleway-modules/.github/main/profile/assets/modules/tf-scaleway-redis-logo.png" alt="TF Scaleway Redis" width="600">
</p>

# Scaleway Managed Database for Redis Terraform Module

[![License: Apache 2.0][apache-shield]][apache]
[![OpenTofu | Terraform >= 1.11][terraform-badge]][terraform-url]
[![Scaleway provider ~> 2.89][scaleway-badge]][scaleway-url]
[![Latest release][release-badge]][release-url]
[![Pipeline status][pipeline-badge]][pipeline-url]
[![GitHub mirror][github-badge]][github-url]

A Terraform/OpenTofu module for one Scaleway Managed Database for Redis cluster: standalone, high availability or cluster mode, secure by default (TLS on, private network first, public endpoint only as an explicit opt-in with ACL rules, admin password that never reaches the state or the plan).

## Features

- **Secure defaults**: TLS enabled, no public endpoint unless `public_endpoint = true`, `0.0.0.0/0` rejected unless `allow_public_access = true`
- **Write-only ephemeral admin password**: sent through `password_wo`, never in the state or the plan
- **Private network first**: IPAM or static IPs through `private_network`
- **Three sizes**: standalone (1 node), high availability (2 nodes), cluster mode (3 nodes or more)
- **Plan-time guards**: validations, preconditions and warning checks (`tls_disabled`, `acl_wide_ranges`, `cluster_mode_ip_headroom`)

## Quick Start

### Prerequisites

- OpenTofu >= 1.11.0 or Terraform >= 1.11.0
- A Scaleway account with API credentials configured for the `scaleway/scaleway` provider (`~> 2.89`, the floor is set by `password_wo`, provider 2.69.0)

### Private cluster (default path)

```hcl
resource "scaleway_vpc_private_network" "this" {
  name = "redis"
}

module "redis" {
  source = "git::https://gitlab.com/leminnov/terraform/modules/scaleway-redis.git?ref=v1.0.0"

  name                = "my-redis"
  redis_version       = "8.6.6"
  node_type           = "RED1-MICRO"
  admin_user          = { name = "admin" }
  admin_user_password = var.admin_password # ephemeral variable, never stored in state
  private_network     = { pn_id = scaleway_vpc_private_network.this.id }
}
```

### Public endpoint (explicit opt-in)

```hcl
module "redis" {
  source = "git::https://gitlab.com/leminnov/terraform/modules/scaleway-redis.git?ref=v1.0.0"

  name                = "my-redis"
  redis_version       = "8.6.6"
  node_type           = "RED1-MICRO"
  admin_user          = { name = "admin" }
  admin_user_password = var.admin_password

  public_endpoint = true
  acl_rules = {
    office = { ip = "203.0.113.0/24", description = "Office" }
  }
}
```

A cluster has a private network or a public endpoint, never both: the provider's ACL conflicts with a private network. A public endpoint needs at least one ACL rule and TLS.

### Providing the password

`admin_user_password` is an ephemeral, sensitive input without default. Pass it from an ephemeral source or with `TF_VAR_admin_user_password`; to rotate it, set the new value and increment `admin_user.password_version`.

### Replacement (data loss)

These changes REPLACE the cluster and destroy its data; review the plan for `forces replacement`:

| Change | Result |
|--------|--------|
| `tls_enabled` | replaced |
| `zone` | replaced |
| `cluster_size` from `1` to another size, or to a smaller size | replaced |
| `cluster_size` grown while it is 2 or more | migrated in place |
| `redis_version`, `node_type` upgrade | migrated in place (never downgraded) |

The module cannot read the prior state, so it cannot refuse a replacement itself (`DEVIATION(terraform-security)`, see `openspec/`); protect production with plan review or a plan-time policy. In cluster mode (3 nodes or more) the private network cannot be edited after creation: give spare `service_ips`, or use IPAM, to be able to scale out.

### What lands in state

Cluster attributes, ACL rules, endpoint IDs, addresses and ports, `password_wo_version` and the public TLS certificate. **No password**: it is write-only and ephemeral, and the provider's `connection_string` carries no user information. See [SECURITY.md](SECURITY.md).

### Input reference

| Input | Notes |
|-------|-------|
| `name`, `redis_version`, `node_type`, `admin_user`, `admin_user_password` | Required. `redis_version` is `x.y.z`; `node_type` starts with `RED1-` |
| `cluster_size` | `1` standalone (default), `2` HA, `3`+ cluster mode |
| `tls_enabled` | Default `true`; `false` only with a private network |
| `private_network` | `{ pn_id, service_ips }`; `service_ips = null` uses IPAM; static IPs are IPv4 CIDRs, at least one per node |
| `public_endpoint`, `acl_rules`, `allow_public_access` | Public exposure opt-in, its ACL (IPv4 CIDRs), and the `0.0.0.0/0` safety flag |
| `settings`, `tags`, `project_id`, `zone` | Redis settings, `key=value` tags, project and zone (`null` uses the provider defaults) |

Outputs: `project_id`, `cluster_id`, `cluster_zone`, `cluster_certificate` (public certificate, not sensitive), `public_endpoint`, `private_endpoint`, `connection_host`, `connection_port`.

## Examples

- [Minimal](./examples/minimal/) - standalone cluster on a private network (IPAM)
- [Complete](./examples/complete/) - public endpoint with ACL rules, settings and tags

## Compatibility

Records what was applied against a real account before each release (see [TESTING.md](TESTING.md)).

| Module | OpenTofu | Terraform | Provider | Examples applied |
|--------|----------|-----------|----------|------------------|
| 1.0.0 | 1.13.10 (validate, unit tests, integration, example); Terraform 1.17.2 validates the module and examples | 1.17.2 (validate only) | 2.93.0 | Applied 2026-11-28 in fr-par-1: integration fixture `owner` (standalone `RED1-MICRO`, private network with IPAM, TLS on; ready, empty second plan, destroyed, no leftover) and `examples/complete` (public endpoint with ACL, settings, tags; apply in about 4 minutes, empty second plan, destroyed, no leftover). HA, cluster mode, static `service_ips` and `least` mode untested against a real account |

CI validates the module and every example on OpenTofu and Terraform and runs the unit suite on OpenTofu. HA, cluster mode and static `service_ips` are covered by the unit suite only.

## Testing

See [TESTING.md](TESTING.md): `mise run test` (unit), `mise run test-integration` (real account).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_scaleway"></a> [scaleway](#requirement\_scaleway) | ~> 2.89 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_scaleway"></a> [scaleway](#provider\_scaleway) | ~> 2.89 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [scaleway_redis_cluster.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/redis_cluster) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_acl_rules"></a> [acl\_rules](#input\_acl\_rules) | ACL rules of the public endpoint, keyed by a stable reference: `ip` is an IPv4 address or range in CIDR notation and `description` a label. Required with `public_endpoint = true`, must be empty otherwise. | <pre>map(object({<br/>    ip          = string<br/>    description = string<br/>  }))</pre> | `{}` | no |
| <a name="input_admin_user"></a> [admin\_user](#input\_admin\_user) | Admin user created with the cluster: `name` and an optional `password_version` (default 1) that is bumped to apply a new `admin_user_password`. | <pre>object({<br/>    name             = string<br/>    password_version = optional(number, 1)<br/>  })</pre> | n/a | yes |
| <a name="input_admin_user_password"></a> [admin\_user\_password](#input\_admin\_user\_password) | Password of the admin user, sent through the write-only `password_wo` argument so it never lands in the state or the plan (OpenTofu/Terraform 1.11 or later). Provide it from an ephemeral source or `TF_VAR_admin_user_password`; bump `admin_user.password_version` to apply a new value. 8 to 128 characters with an uppercase letter, a lowercase letter, a digit and a special character. | `string` | n/a | yes |
| <a name="input_allow_public_access"></a> [allow\_public\_access](#input\_allow\_public\_access) | Safety flag that allows unrestricted public access (`0.0.0.0/0`) in `acl_rules` and silences the warning about other very wide ranges. Enabling it exposes the cluster to the internet, so prefer a private network or specific IP allowlists. | `bool` | `false` | no |
| <a name="input_cluster_size"></a> [cluster\_size](#input\_cluster\_size) | Number of nodes: `1` standalone, `2` high availability (one standby node), `3` or more cluster mode. WARNING: going from `1` to any other size, or to a smaller size, REPLACES the cluster and destroys its data; growing a cluster of 2 or more nodes migrates it in place. Review the plan for `forces replacement`. | `number` | `1` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the cluster. Must start with a letter, contain only letters, numbers and hyphens, and be 1 to 63 characters long. | `string` | n/a | yes |
| <a name="input_node_type"></a> [node\_type](#input\_node\_type) | Node type of the cluster, which sets its CPU and RAM, for example `RED1-MICRO` or `RED1-M`. Must start with `RED1-`; availability varies by zone. A node type can be upgraded in place but never downgraded. | `string` | n/a | yes |
| <a name="input_private_network"></a> [private\_network](#input\_private\_network) | Private network of the cluster: `pn_id` is the private network ID (UUID, or `<region>/<uuid>` as returned by `scaleway_vpc_private_network`; the provider ignores the region prefix when comparing) and `service_ips` optionally lists static IPv4 addresses in CIDR notation, at least one per node; `null` for `service_ips` lets IPAM assign them. A cluster in cluster mode (3 nodes or more) cannot change its private network afterwards, so give spare addresses to scale out. Set exactly one of `private_network` or `public_endpoint = true`. | <pre>object({<br/>    pn_id       = string<br/>    service_ips = optional(list(string))<br/>  })</pre> | `null` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Scaleway Project ID (UUID) in which the cluster is created. `null` uses the default project of the provider configuration; the project actually used is exposed by the `project_id` output. | `string` | `null` | no |
| <a name="input_public_endpoint"></a> [public\_endpoint](#input\_public\_endpoint) | Explicit opt-in for a public endpoint, reachable from the internet through `acl_rules` (at least one is required). Mutually exclusive with `private_network`: the cluster has one or the other. | `bool` | `false` | no |
| <a name="input_redis_version"></a> [redis\_version](#input\_redis\_version) | Redis version of the cluster as `x.y.z`, for example `8.6.6` (list the available ones with `scw redis version list`). Sent to the provider as `version`. A version can be upgraded in place but never downgraded. | `string` | n/a | yes |
| <a name="input_settings"></a> [settings](#input\_settings) | Redis settings of the cluster as a map of strings, for example `{ maxclients = "1000" }`. List the settings of a version with `scw redis settings list`. | `map(string)` | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to the cluster, each of the form `key=value` (for example `env=prod`). | `list(string)` | `[]` | no |
| <a name="input_tls_enabled"></a> [tls\_enabled](#input\_tls\_enabled) | Enables TLS on the cluster; recommended. Changing it REPLACES the cluster and destroys its data. `false` is only allowed with a `private_network` and raises the `tls_disabled` warning. | `bool` | `true` | no |
| <a name="input_zone"></a> [zone](#input\_zone) | Scaleway zone in which the cluster is deployed, for example `fr-par-1`. `null` uses the zone of the provider configuration. Changing it recreates the cluster. | `string` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_cluster_certificate"></a> [cluster\_certificate](#output\_cluster\_certificate) | The PEM-encoded public TLS certificate of the cluster, empty when TLS is disabled. Not a secret. |
| <a name="output_cluster_id"></a> [cluster\_id](#output\_cluster\_id) | The ID of the Redis cluster, in the form `<zone>/<uuid>`. |
| <a name="output_cluster_zone"></a> [cluster\_zone](#output\_cluster\_zone) | The zone where the Redis cluster is deployed. |
| <a name="output_connection_host"></a> [connection\_host](#output\_connection\_host) | The IP address for connections: the first IP of the private endpoint, else of the public endpoint, else null. |
| <a name="output_connection_port"></a> [connection\_port](#output\_connection\_port) | The TCP port matching `connection_host`, null when there is no endpoint. |
| <a name="output_private_endpoint"></a> [private\_endpoint](#output\_private\_endpoint) | Private network endpoint of the cluster (`ips`, `port` and `endpoint_id`), null when it has none. |
| <a name="output_project_id"></a> [project\_id](#output\_project\_id) | The ID of the Scaleway project of the cluster (the provider default project when the project\_id input is null). |
| <a name="output_public_endpoint"></a> [public\_endpoint](#output\_public\_endpoint) | Public endpoint of the cluster (`ips` and `port`), null when it has none. |
<!-- END_TF_DOCS -->

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for details.

Copyright 2026 - This module is independently maintained and not affiliated with Scaleway.

## Disclaimer

This module is provided "as is" without warranty of any kind. Always test in non-production environments first.

---

[apache-shield]: https://img.shields.io/badge/License-Apache%202.0-blue
[apache]: https://opensource.org/licenses/Apache-2.0
[terraform-badge]: https://img.shields.io/badge/OpenTofu%20%7C%20Terraform-%E2%89%A5%201.11-7B42BC
[terraform-url]: https://opentofu.org
[scaleway-badge]: https://img.shields.io/badge/Scaleway%20provider-~%3E%202.89-4F0599
[scaleway-url]: https://registry.terraform.io/providers/scaleway/scaleway/latest
[release-badge]: https://img.shields.io/gitlab/v/release/leminnov/terraform/modules/scaleway-redis?sort=semver&logo=gitlab
[release-url]: https://gitlab.com/leminnov/terraform/modules/scaleway-redis/-/releases
[pipeline-badge]: https://gitlab.com/leminnov/terraform/modules/scaleway-redis/badges/main/pipeline.svg
[pipeline-url]: https://gitlab.com/leminnov/terraform/modules/scaleway-redis/-/pipelines?ref=main
[github-badge]: https://img.shields.io/badge/GitHub-mirror-181717?logo=github
[github-url]: https://github.com/tf-scaleway-modules/terraform-scaleway-redis
