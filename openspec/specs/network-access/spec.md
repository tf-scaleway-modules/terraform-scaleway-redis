# network-access Specification

## Purpose
Private network attachment, explicit public endpoint opt-in, ACL rules, the public-access guard, network warnings and the endpoint outputs.

## Requirements

### Requirement: Private network attachment
When `private_network` is not null the cluster SHALL have one `private_network` block with `id = pn_id` and `service_ips`; when `service_ips` is null no address is sent and IPAM assigns them; when `private_network` is null no block is set.

#### Scenario: IPAM
- **WHEN** `private_network = { pn_id = "<uuid>" }`
- **THEN** the cluster is attached to that private network and no `service_ips` is sent

#### Scenario: Static addresses
- **WHEN** `private_network = { pn_id = "<uuid>", service_ips = ["10.12.1.10/20"] }`
- **THEN** the cluster is attached with that address

#### Scenario: No private network
- **WHEN** `private_network` is null
- **THEN** the cluster has no `private_network` block

### Requirement: Private network validation
`private_network.pn_id` SHALL be a lowercase UUID, optionally prefixed by its region (`fr-par/<uuid>`, the form `scaleway_vpc_private_network` returns), each `service_ips` entry SHALL be IPv4 in CIDR notation, and when `service_ips` is set it MUST contain at least `cluster_size` entries.

#### Scenario: Invalid private network ID
- **WHEN** `private_network = { pn_id = "pn-1" }`
- **THEN** the plan is rejected with "private_network.pn_id must be a UUID, optionally prefixed by its region (<region>/<uuid>, the id of scaleway_vpc_private_network)."

#### Scenario: Plain IP without a prefix
- **WHEN** `service_ips = ["10.12.1.10"]`
- **THEN** the plan is rejected with "service_ips must be IPv4 addresses in CIDR notation (e.g., '10.12.1.10/20')."

#### Scenario: Fewer addresses than nodes
- **WHEN** `cluster_size = 3` and `service_ips` has two entries
- **THEN** the plan is rejected with "private_network.service_ips needs at least one address per node (cluster_size)."

### Requirement: Explicit public exposure
`public_endpoint` (`bool`, default `false`) SHALL be the explicit opt-in for a public endpoint. A cluster MUST have a private network or `public_endpoint = true`, and MUST NOT have both (the provider's `acl` conflicts with `private_network`, so a public endpoint next to a private network cannot be configured).

#### Scenario: Neither private nor public
- **WHEN** `private_network` is null and `public_endpoint` is `false`
- **THEN** the plan is rejected with "Attach a private network or set public_endpoint = true."

#### Scenario: Private network and public endpoint
- **WHEN** `private_network` is set and `public_endpoint = true`
- **THEN** the plan is rejected with "public_endpoint cannot be combined with private_network: the provider cannot expose a private cluster publicly."

#### Scenario: Public endpoint
- **WHEN** `private_network` is null, `public_endpoint = true` and `acl_rules` has one entry
- **THEN** the cluster is planned without a `private_network` block and with that ACL rule

### Requirement: ACL rules
The module SHALL create one `acl` block per `acl_rules` entry (`map(object({ ip = string, description = string }))`, default `{}`) on the cluster. When `public_endpoint` is `true`, `acl_rules` MUST have at least one entry; when it is `false`, `acl_rules` MUST be empty.

#### Scenario: Office and VPN rules
- **WHEN** `public_endpoint = true` and `acl_rules` has `office` (`203.0.113.0/24`) and `vpn` (`10.0.0.0/8`)
- **THEN** the cluster is planned with two ACL rules

#### Scenario: Public cluster without rules
- **WHEN** `public_endpoint = true` and `acl_rules` is `{}`
- **THEN** the plan is rejected with "A public endpoint needs at least one acl_rules entry."

#### Scenario: Rules without a public endpoint
- **WHEN** `public_endpoint` is `false` and `acl_rules` has one entry
- **THEN** the plan is rejected with "acl_rules only apply to a public endpoint: set public_endpoint = true or remove them."

### Requirement: ACL rule address validation
Each `acl_rules[*].ip` SHALL be IPv4 in CIDR notation.

#### Scenario: Plain IP without a prefix
- **WHEN** an ACL rule has `ip = "203.0.113.5"`
- **THEN** the plan is rejected with "ACL rule IP must be a valid IPv4 CIDR notation (e.g., '192.168.1.0/24' or '10.0.0.1/32')."

### Requirement: Public access guard
A rule whose `ip` is exactly `0.0.0.0/0` SHALL be rejected at plan time unless `allow_public_access` is `true` (default `false`).

#### Scenario: Open to the world
- **WHEN** an ACL rule has `ip = "0.0.0.0/0"` and `allow_public_access` is `false`
- **THEN** the plan is rejected with "ACL rule 0.0.0.0/0 (public access) is not allowed unless allow_public_access is set to true."

#### Scenario: Explicit opt-in
- **WHEN** an ACL rule has `ip = "0.0.0.0/0"` and `allow_public_access = true`
- **THEN** the plan succeeds

### Requirement: Network warnings
A `check` named `acl_wide_ranges` SHALL warn when a rule other than `0.0.0.0/0` has a prefix shorter than `/8`, unless `allow_public_access` is `true`. A `check` named `cluster_mode_ip_headroom` SHALL warn when `cluster_size >= 3`, `service_ips` is set and has exactly `cluster_size` entries, because a cluster-mode private network cannot be edited later. None blocks the plan.

#### Scenario: Very wide range
- **WHEN** an ACL rule has `ip = "0.0.0.0/1"`
- **THEN** the plan succeeds and `acl_wide_ranges` warns

#### Scenario: No spare static address
- **WHEN** `cluster_size = 3` and `service_ips` has three entries
- **THEN** the plan succeeds and `cluster_mode_ip_headroom` warns that the cluster cannot be scaled out later

### Requirement: Endpoint outputs
`public_endpoint` SHALL be an object with `ips` and `port`, and `private_endpoint` an object with `ips`, `port` and `endpoint_id`, each `null` when the endpoint does not exist. `connection_host` SHALL be the first IP of the private endpoint, else of the public endpoint, else `null`; `connection_port` the matching port.

#### Scenario: Private-only cluster
- **WHEN** `private_network` is set
- **THEN** `public_endpoint` is `null` and `connection_host` is the first private IP

#### Scenario: Public cluster
- **WHEN** `public_endpoint = true`
- **THEN** `private_endpoint` is `null` and `connection_host` is the first public IP
