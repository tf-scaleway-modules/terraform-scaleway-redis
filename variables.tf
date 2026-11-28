# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║                              INPUT VARIABLES                                 ║
# ║                                                                              ║
# ║  Configurable parameters for a Scaleway Managed Database for Redis cluster.  ║
# ║  Variables are organized by theme with validation.                           ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ==============================================================================
# Project and Location
# ==============================================================================

variable "project_id" {
  description = "Scaleway Project ID (UUID) in which the cluster is created. `null` uses the default project of the provider configuration; the project actually used is exposed by the `project_id` output."
  type        = string
  default     = null

  validation {
    condition     = var.project_id == null || can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.project_id))
    error_message = "Project ID must be a valid UUID format."
  }
}

variable "zone" {
  description = "Scaleway zone in which the cluster is deployed, for example `fr-par-1`. `null` uses the zone of the provider configuration. Changing it recreates the cluster."
  type        = string
  default     = null

  validation {
    condition     = var.zone == null || contains(["fr-par-1", "fr-par-2", "nl-ams-1", "nl-ams-2", "pl-waw-1", "pl-waw-2"], var.zone)
    error_message = "Zone must be one of: fr-par-1, fr-par-2, nl-ams-1, nl-ams-2, pl-waw-1, pl-waw-2 (the zones where Redis is offered)."
  }
}

# ==============================================================================
# Cluster Configuration
# ==============================================================================

variable "name" {
  description = "Name of the cluster. Must start with a letter, contain only letters, numbers and hyphens, and be 1 to 63 characters long."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{0,62}$", var.name))
    error_message = "Cluster name must start with a letter, contain only letters, numbers, and hyphens, and be 1-63 characters."
  }
}

variable "redis_version" {
  description = "Redis version of the cluster as `x.y.z`, for example `8.6.6` (list the available ones with `scw redis version list`). Sent to the provider as `version`. A version can be upgraded in place but never downgraded."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.redis_version))
    error_message = "redis_version must be a three-part Redis version such as 8.6.6."
  }
}

variable "node_type" {
  description = "Node type of the cluster, which sets its CPU and RAM, for example `RED1-MICRO` or `RED1-M`. Must start with `RED1-`; availability varies by zone. A node type can be upgraded in place but never downgraded."
  type        = string

  validation {
    condition     = can(regex("^RED1-", var.node_type))
    error_message = "Node type must start with 'RED1-' (for example RED1-MICRO)."
  }
}

variable "cluster_size" {
  description = "Number of nodes: `1` standalone, `2` high availability (one standby node), `3` or more cluster mode. WARNING: going from `1` to any other size, or to a smaller size, REPLACES the cluster and destroys its data; growing a cluster of 2 or more nodes migrates it in place. Review the plan for `forces replacement`."
  type        = number
  default     = 1

  validation {
    condition     = var.cluster_size >= 1 && floor(var.cluster_size) == var.cluster_size
    error_message = "Cluster size must be a whole number of at least 1 (1 standalone, 2 high availability, 3 or more cluster mode)."
  }
}

variable "settings" {
  description = "Redis settings of the cluster as a map of strings, for example `{ maxclients = \"1000\" }`. List the settings of a version with `scw redis settings list`."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Tags applied to the cluster, each of the form `key=value` (for example `env=prod`)."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for tag in var.tags : can(regex("^[^=\\s][^=]*=.*$", tag))])
    error_message = "Each tag must be of the form key=value."
  }
}

# ==============================================================================
# Admin User
# ==============================================================================

variable "admin_user" {
  description = "Admin user created with the cluster: `name` and an optional `password_version` (default 1) that is bumped to apply a new `admin_user_password`."
  type = object({
    name             = string
    password_version = optional(number, 1)
  })

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,62}$", var.admin_user.name))
    error_message = "Admin username must start with a letter, contain only letters, numbers, and underscores, and be 1-63 characters."
  }
}

variable "admin_user_password" {
  description = "Password of the admin user, sent through the write-only `password_wo` argument so it never lands in the state or the plan (OpenTofu/Terraform 1.11 or later). Provide it from an ephemeral source or `TF_VAR_admin_user_password`; bump `admin_user.password_version` to apply a new value. 8 to 128 characters with an uppercase letter, a lowercase letter, a digit and a special character."
  type        = string
  sensitive   = true
  ephemeral   = true

  validation {
    condition = (
      length(var.admin_user_password) >= 8 &&
      length(var.admin_user_password) <= 128 &&
      can(regex("[A-Z]", var.admin_user_password)) &&
      can(regex("[a-z]", var.admin_user_password)) &&
      can(regex("[0-9]", var.admin_user_password)) &&
      can(regex("[!@#$%^&*()_+\\-=\\[\\]{}|;:,.<>?]", var.admin_user_password))
    )
    error_message = "Password must be 8-128 characters with at least one uppercase, lowercase, digit, and special character."
  }
}

# ==============================================================================
# Security and Network
# ==============================================================================

variable "tls_enabled" {
  description = "Enables TLS on the cluster; recommended. Changing it REPLACES the cluster and destroys its data. `false` is only allowed with a `private_network` and raises the `tls_disabled` warning."
  type        = bool
  default     = true
}

variable "private_network" {
  description = "Private network of the cluster: `pn_id` is the private network ID (UUID, or `<region>/<uuid>` as returned by `scaleway_vpc_private_network`; the provider ignores the region prefix when comparing) and `service_ips` optionally lists static IPv4 addresses in CIDR notation, at least one per node; `null` for `service_ips` lets IPAM assign them. A cluster in cluster mode (3 nodes or more) cannot change its private network afterwards, so give spare addresses to scale out. Set exactly one of `private_network` or `public_endpoint = true`."
  type = object({
    pn_id       = string
    service_ips = optional(list(string))
  })
  default = null

  validation {
    condition     = var.private_network == null || can(regex("^([a-z]{2}-[a-z]{3}/)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.private_network.pn_id))
    error_message = "private_network.pn_id must be a UUID, optionally prefixed by its region (<region>/<uuid>, the id of scaleway_vpc_private_network)."
  }

  validation {
    condition = var.private_network == null || var.private_network.service_ips == null || alltrue([
      for ip in var.private_network.service_ips : can(cidrhost(ip, 0)) && can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", ip))
    ])
    error_message = "service_ips must be IPv4 addresses in CIDR notation (e.g., '10.12.1.10/20')."
  }
}

variable "public_endpoint" {
  description = "Explicit opt-in for a public endpoint, reachable from the internet through `acl_rules` (at least one is required). Mutually exclusive with `private_network`: the cluster has one or the other."
  type        = bool
  default     = false
}

variable "acl_rules" {
  description = "ACL rules of the public endpoint, keyed by a stable reference: `ip` is an IPv4 address or range in CIDR notation and `description` a label. Required with `public_endpoint = true`, must be empty otherwise."
  type = map(object({
    ip          = string
    description = string
  }))
  default = {}

  validation {
    condition = alltrue([
      for rule in var.acl_rules : can(cidrhost(rule.ip, 0)) && can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", rule.ip))
    ])
    error_message = "ACL rule IP must be a valid IPv4 CIDR notation (e.g., '192.168.1.0/24' or '10.0.0.1/32')."
  }
}

variable "allow_public_access" {
  description = "Safety flag that allows unrestricted public access (`0.0.0.0/0`) in `acl_rules` and silences the warning about other very wide ranges. Enabling it exposes the cluster to the internet, so prefer a private network or specific IP allowlists."
  type        = bool
  default     = false
}
