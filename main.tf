# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║                              REDIS CLUSTER                                   ║
# ║                                                                              ║
# ║  One Scaleway Managed Database for Redis cluster.                            ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

resource "scaleway_redis_cluster" "this" {
  name         = var.name
  version      = var.redis_version
  node_type    = var.node_type
  cluster_size = var.cluster_size
  tls_enabled  = var.tls_enabled
  settings     = var.settings
  tags         = var.tags
  zone         = var.zone
  project_id   = var.project_id

  # Admin user; the password is write-only (never in state or plan).
  user_name           = var.admin_user.name
  password_wo         = var.admin_user_password
  password_wo_version = var.admin_user.password_version

  dynamic "private_network" {
    for_each = var.private_network == null ? [] : [var.private_network]

    content {
      id          = private_network.value.pn_id
      service_ips = private_network.value.service_ips
    }
  }

  dynamic "acl" {
    for_each = var.acl_rules

    content {
      ip          = acl.value.ip
      description = acl.value.description
    }
  }

  lifecycle {
    # Public exposure is an explicit opt-in
    precondition {
      condition     = var.private_network != null || var.public_endpoint
      error_message = "Attach a private network or set public_endpoint = true."
    }

    # The provider's acl conflicts with private_network: no private cluster with a public endpoint
    precondition {
      condition     = var.private_network == null || !var.public_endpoint
      error_message = "public_endpoint cannot be combined with private_network: the provider cannot expose a private cluster publicly."
    }

    precondition {
      condition     = !var.public_endpoint || length(var.acl_rules) > 0
      error_message = "A public endpoint needs at least one acl_rules entry."
    }

    precondition {
      condition     = var.public_endpoint || length(var.acl_rules) == 0
      error_message = "acl_rules only apply to a public endpoint: set public_endpoint = true or remove them."
    }

    # Prevent public access unless explicitly allowed
    precondition {
      condition     = var.allow_public_access || !anytrue([for rule in var.acl_rules : rule.ip == "0.0.0.0/0"])
      error_message = "ACL rule 0.0.0.0/0 (public access) is not allowed unless allow_public_access is set to true."
    }

    precondition {
      condition     = var.private_network == null || var.private_network.service_ips == null || length(var.private_network.service_ips) >= var.cluster_size
      error_message = "private_network.service_ips needs at least one address per node (cluster_size)."
    }

    # Plaintext Redis is never public
    precondition {
      condition     = var.tls_enabled || var.private_network != null
      error_message = "tls_enabled = false is only allowed with a private_network: a public endpoint must use TLS."
    }
  }
}
