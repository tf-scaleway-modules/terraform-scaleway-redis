# cluster Specification

## Purpose
The Scaleway Redis cluster resource: name, version and node type validation, cluster size modes (standalone, high availability, cluster mode), replacement behaviour, TLS default, admin user, settings and tags.

## Requirements

### Requirement: Single Redis cluster
The module SHALL create exactly one `scaleway_redis_cluster` named `this` with `name`, `redis_version` (sent as `version`), `node_type`, `cluster_size`, `tls_enabled`, `settings`, `tags`, `zone` and `project_id` taken from the inputs and `user_name` taken from `admin_user.name`. `project_id` and `zone` are sent only when set.

#### Scenario: Minimal cluster
- **WHEN** the required inputs and a `private_network` are set
- **THEN** one standalone cluster is planned with TLS enabled

#### Scenario: Provider defaults
- **WHEN** `project_id` and `zone` are `null`
- **THEN** the cluster receives neither and the provider defaults apply

### Requirement: Cluster name validation
`name` SHALL start with a letter, contain only letters, digits and hyphens, and be 1 to 63 characters long.

#### Scenario: Name starting with a digit
- **WHEN** `name = "1redis"`
- **THEN** the plan is rejected with "Cluster name must start with a letter, contain only letters, numbers, and hyphens, and be 1-63 characters."

#### Scenario: Name with an underscore
- **WHEN** `name = "my_redis"`
- **THEN** the plan is rejected with the same message

### Requirement: Version and node type validation
`redis_version` SHALL be a three-part number (`x.y.z`, for example `8.6.6`) and `node_type` SHALL start with `RED1-` (for example `RED1-MICRO`).

#### Scenario: Partial version
- **WHEN** `redis_version = "7.2"`
- **THEN** the plan is rejected with "redis_version must be a three-part Redis version such as 8.6.6."

#### Scenario: Unknown node family
- **WHEN** `node_type = "db-dev-s"`
- **THEN** the plan is rejected with "Node type must start with 'RED1-' (for example RED1-MICRO)."

### Requirement: Cluster size modes
`cluster_size` SHALL be a whole number of at least 1 (default `1`): 1 is standalone, 2 is high availability with one standby node, 3 or more is cluster mode. The value is always sent to the provider.

#### Scenario: High availability
- **WHEN** `cluster_size = 2`
- **THEN** a two-node cluster is planned

#### Scenario: Cluster mode
- **WHEN** `cluster_size = 3`
- **THEN** a three-node cluster mode cluster is planned

#### Scenario: Zero nodes
- **WHEN** `cluster_size = 0`
- **THEN** the plan is rejected with "Cluster size must be a whole number of at least 1 (1 standalone, 2 high availability, 3 or more cluster mode)."

#### Scenario: Fractional size
- **WHEN** `cluster_size = 2.5`
- **THEN** the plan is rejected with the same message

### Requirement: Replacement behaviour is documented
Changing `tls_enabled` SHALL replace the cluster; changing `cluster_size` SHALL replace it when leaving standalone (1 to another value) or when decreasing, and migrates it in place when increasing from 2 or more. Replacement destroys the data. The descriptions of `cluster_size` and `tls_enabled` and the README SHALL state these rules. The module does not block a replacement: it cannot read prior state, the provider plan shows `forces replacement`.

#### Scenario: Turning TLS off
- **WHEN** an applied cluster has `tls_enabled = true` and the caller sets `false`
- **THEN** the plan shows the cluster as replaced (`forces replacement`)

#### Scenario: Growing a cluster-mode cluster
- **WHEN** an applied cluster has `cluster_size = 3` and the caller sets `4`
- **THEN** the plan shows an in-place update

#### Scenario: Leaving standalone
- **WHEN** an applied cluster has `cluster_size = 1` and the caller sets `3`
- **THEN** the plan shows the cluster as replaced

### Requirement: TLS on by default
`tls_enabled` SHALL default to `true`. `tls_enabled = false` MUST be rejected when `private_network` is null, so plaintext Redis is never public. With a private network, a `check` named `tls_disabled` SHALL warn, without blocking.

#### Scenario: Default TLS
- **WHEN** `tls_enabled` is not set
- **THEN** the cluster is planned with TLS enabled and `cluster_certificate` is the PEM certificate

#### Scenario: TLS disabled on a public endpoint
- **WHEN** `tls_enabled = false`, `public_endpoint = true` and `private_network` is null
- **THEN** the plan is rejected with "tls_enabled = false is only allowed with a private_network: a public endpoint must use TLS."

#### Scenario: TLS disabled warning
- **WHEN** `tls_enabled = false` and `private_network` is set
- **THEN** the plan succeeds and the `tls_disabled` check warns that traffic is not encrypted

### Requirement: Admin user
`admin_user.name` SHALL start with a letter, contain only letters, digits and underscores, and be 1 to 63 characters long; `admin_user.password_version` defaults to `1`.

#### Scenario: Invalid admin name
- **WHEN** `admin_user = { name = "1admin" }`
- **THEN** the plan is rejected with "Admin username must start with a letter, contain only letters, numbers, and underscores, and be 1-63 characters."

### Requirement: Settings and tags
`settings` (`map(string)`, default `{}`) SHALL be passed to the cluster as is and `tags` (`list(string)`, default `[]`) SHALL be applied to the cluster; each tag MUST be of the form `key=value`.

#### Scenario: Settings
- **WHEN** `settings = { maxclients = "1000" }`
- **THEN** the cluster is planned with that setting

#### Scenario: Tag without a value
- **WHEN** `tags = ["prod"]`
- **THEN** the plan is rejected with "Each tag must be of the form key=value."

#### Scenario: Tags
- **WHEN** `tags = ["env=prod", "team=data"]`
- **THEN** the cluster is planned with those two tags in that order
