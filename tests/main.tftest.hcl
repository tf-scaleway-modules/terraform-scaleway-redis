mock_provider "scaleway" {
  mock_resource "scaleway_redis_cluster" {
    defaults = {
      id          = "fr-par-1/11111111-2222-3333-4444-555555555555"
      certificate = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----"
    }
  }
}

variables {
  name                = "test-redis"
  redis_version       = "8.6.6"
  node_type           = "RED1-MICRO"
  admin_user          = { name = "admin" }
  admin_user_password = "Passw0rd!Passw0rd"
  private_network     = { pn_id = "11111111-2222-3333-4444-555555555555" }
}

# ------------------------------------------------------------------------------
# Happy paths
# ------------------------------------------------------------------------------

run "minimal_private_ipam" {
  command = plan

  assert {
    condition = (
      scaleway_redis_cluster.this.tls_enabled &&
      scaleway_redis_cluster.this.cluster_size == 1 &&
      scaleway_redis_cluster.this.version == "8.6.6" &&
      scaleway_redis_cluster.this.user_name == "admin" &&
      scaleway_redis_cluster.this.password_wo_version == 1 &&
      length(scaleway_redis_cluster.this.private_network) == 1 &&
      length(scaleway_redis_cluster.this.acl) == 0
    )
    error_message = "Defaults: TLS on, standalone, write-only password version 1, one private network, no ACL"
  }
}

run "private_static_ips" {
  command = plan

  variables {
    private_network = {
      pn_id       = "11111111-2222-3333-4444-555555555555"
      service_ips = ["10.12.1.10/20"]
    }
  }

  assert {
    condition     = one(scaleway_redis_cluster.this.private_network).service_ips == tolist(["10.12.1.10/20"])
    error_message = "service_ips must be sent as given"
  }
}

run "public_endpoint_with_acl" {
  command = plan

  variables {
    private_network     = null
    public_endpoint     = true
    acl_rules           = { office = { ip = "203.0.113.0/24", description = "Office" } }
    project_id          = "99999999-2222-3333-4444-555555555555"
    zone                = "fr-par-1"
    settings            = { maxclients = "1000" }
    tags                = ["env=prod", "team=data"]
    admin_user          = { name = "admin", password_version = 3 }
    admin_user_password = "Passw0rd!Passw0rd"
  }

  assert {
    condition = (
      length(scaleway_redis_cluster.this.private_network) == 0 &&
      length(scaleway_redis_cluster.this.acl) == 1 &&
      scaleway_redis_cluster.this.project_id == "99999999-2222-3333-4444-555555555555" &&
      scaleway_redis_cluster.this.zone == "fr-par-1" &&
      scaleway_redis_cluster.this.settings["maxclients"] == "1000" &&
      scaleway_redis_cluster.this.tags == tolist(["env=prod", "team=data"]) &&
      scaleway_redis_cluster.this.password_wo_version == 3
    )
    error_message = "Public endpoint: no private network, one ACL rule, inputs passed through"
  }
}

run "high_availability" {
  command = plan

  variables {
    cluster_size = 2
  }

  assert {
    condition     = scaleway_redis_cluster.this.cluster_size == 2
    error_message = "cluster_size 2 is high availability"
  }
}

run "cluster_mode_with_spare_ips" {
  command = plan

  variables {
    cluster_size = 3
    private_network = {
      pn_id       = "11111111-2222-3333-4444-555555555555"
      service_ips = ["10.12.1.10/20", "10.12.1.11/20", "10.12.1.12/20", "10.12.1.13/20"]
    }
  }

  assert {
    condition     = scaleway_redis_cluster.this.cluster_size == 3
    error_message = "cluster_size 3 is cluster mode"
  }
}

run "tls_disabled_private_warns_only" {
  command = plan

  variables {
    tls_enabled = false
  }

  expect_failures = [check.tls_disabled]
}

run "public_open_with_opt_in" {
  command = plan

  variables {
    private_network     = null
    public_endpoint     = true
    allow_public_access = true
    acl_rules           = { all = { ip = "0.0.0.0/0", description = "All" } }
  }

  assert {
    condition     = length(scaleway_redis_cluster.this.acl) == 1
    error_message = "0.0.0.0/0 is accepted with allow_public_access"
  }
}

# ------------------------------------------------------------------------------
# Outputs (apply on the mock provider)
# ------------------------------------------------------------------------------

run "outputs_private" {
  command = apply

  variables {
    project_id = "99999999-2222-3333-4444-555555555555"
    zone       = "fr-par-1"
  }

  override_resource {
    target = scaleway_redis_cluster.this
    values = {
      id          = "fr-par-1/11111111-2222-3333-4444-555555555555"
      certificate = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----"
      private_network = {
        endpoint_id = "ep-1"
        port        = 6379
        ips         = ["10.12.1.10"]
        zone        = "fr-par-1"
      }
    }
  }

  assert {
    condition = (
      output.cluster_id == "fr-par-1/11111111-2222-3333-4444-555555555555" &&
      output.cluster_zone == "fr-par-1" &&
      output.project_id == "99999999-2222-3333-4444-555555555555" &&
      startswith(output.cluster_certificate, "-----BEGIN CERTIFICATE-----") &&
      output.public_endpoint == null &&
      output.private_endpoint.ips[0] == "10.12.1.10" &&
      output.private_endpoint.port == 6379 &&
      output.private_endpoint.endpoint_id == "ep-1" &&
      output.connection_host == "10.12.1.10" &&
      output.connection_port == 6379
    )
    error_message = "Private-only cluster: public_endpoint null, connection host and port are the private ones"
  }
}

run "outputs_public" {
  command = apply

  variables {
    private_network = null
    public_endpoint = true
    acl_rules       = { office = { ip = "203.0.113.0/24", description = "Office" } }
  }

  # The public_network block is computed and cannot be overridden: the mock
  # provider generates it, so only its relation to the other outputs is asserted.
  assert {
    condition = (
      output.private_endpoint == null &&
      output.connection_host == try(output.public_endpoint.ips[0], null) &&
      output.connection_port == try(output.public_endpoint.port, null)
    )
    error_message = "Public cluster: private_endpoint null, connection host and port come from the public endpoint"
  }
}

# ------------------------------------------------------------------------------
# Rejected inputs: variable validations
# ------------------------------------------------------------------------------

run "reject_project_id" {
  command = plan
  variables { project_id = "1234" }
  expect_failures = [var.project_id]
}

run "reject_zone_region" {
  command = plan
  variables { zone = "fr-par" }
  expect_failures = [var.zone]
}

run "reject_zone_without_redis" {
  command = plan
  variables { zone = "fr-par-3" }
  expect_failures = [var.zone]
}

run "reject_name_digit_start" {
  command = plan
  variables { name = "1redis" }
  expect_failures = [var.name]
}

run "reject_name_underscore" {
  command = plan
  variables { name = "my_redis" }
  expect_failures = [var.name]
}

run "reject_partial_version" {
  command = plan
  variables { redis_version = "7.2" }
  expect_failures = [var.redis_version]
}

run "reject_node_type" {
  command = plan
  variables { node_type = "db-dev-s" }
  expect_failures = [var.node_type]
}

run "reject_cluster_size_zero" {
  command = plan
  variables { cluster_size = 0 }
  expect_failures = [var.cluster_size]
}

run "reject_cluster_size_fraction" {
  command = plan
  variables { cluster_size = 2.5 }
  expect_failures = [var.cluster_size]
}

run "reject_tag_without_value" {
  command = plan
  variables { tags = ["prod"] }
  expect_failures = [var.tags]
}

run "reject_admin_name" {
  command = plan
  variables { admin_user = { name = "1admin" } }
  expect_failures = [var.admin_user]
}

run "reject_password_too_short" {
  command = plan
  variables { admin_user_password = "Ab1!" }
  expect_failures = [var.admin_user_password]
}

run "reject_password_without_digit" {
  command = plan
  variables { admin_user_password = "Password!!" }
  expect_failures = [var.admin_user_password]
}

run "private_network_regional_id" {
  command = plan

  variables {
    private_network = { pn_id = "fr-par/11111111-2222-3333-4444-555555555555" }
  }

  assert {
    condition     = length(scaleway_redis_cluster.this.private_network) == 1
    error_message = "A regional private network id is accepted"
  }
}

run "reject_pn_id" {
  command = plan
  variables { private_network = { pn_id = "pn-1" } }
  expect_failures = [var.private_network]
}

run "reject_service_ip_without_prefix" {
  command = plan
  variables {
    private_network = { pn_id = "11111111-2222-3333-4444-555555555555", service_ips = ["10.12.1.10"] }
  }
  expect_failures = [var.private_network]
}

run "reject_acl_ip_without_prefix" {
  command = plan
  variables {
    private_network = null
    public_endpoint = true
    acl_rules       = { office = { ip = "203.0.113.5", description = "Office" } }
  }
  expect_failures = [var.acl_rules]
}

# ------------------------------------------------------------------------------
# Rejected inputs: preconditions
# ------------------------------------------------------------------------------

run "reject_neither_private_nor_public" {
  command = plan
  variables { private_network = null }
  expect_failures = [scaleway_redis_cluster.this]
}

run "reject_private_with_public_endpoint" {
  command = plan
  variables {
    public_endpoint = true
    acl_rules       = { office = { ip = "203.0.113.0/24", description = "Office" } }
  }
  expect_failures = [scaleway_redis_cluster.this]
}

run "reject_public_without_acl" {
  command = plan
  variables {
    private_network = null
    public_endpoint = true
  }
  expect_failures = [scaleway_redis_cluster.this]
}

run "reject_acl_without_public_endpoint" {
  command = plan
  variables {
    acl_rules = { office = { ip = "203.0.113.0/24", description = "Office" } }
  }
  expect_failures = [scaleway_redis_cluster.this]
}

run "reject_open_world_without_opt_in" {
  command = plan
  variables {
    private_network = null
    public_endpoint = true
    acl_rules       = { all = { ip = "0.0.0.0/0", description = "All" } }
  }
  expect_failures = [scaleway_redis_cluster.this]
}

run "reject_fewer_ips_than_nodes" {
  command = plan
  variables {
    cluster_size = 3
    private_network = {
      pn_id       = "11111111-2222-3333-4444-555555555555"
      service_ips = ["10.12.1.10/20", "10.12.1.11/20"]
    }
  }
  expect_failures = [scaleway_redis_cluster.this, check.cluster_mode_ip_headroom]
}

run "reject_tls_disabled_on_public_endpoint" {
  command = plan
  variables {
    private_network = null
    public_endpoint = true
    tls_enabled     = false
    acl_rules       = { office = { ip = "203.0.113.0/24", description = "Office" } }
  }
  expect_failures = [scaleway_redis_cluster.this, check.tls_disabled]
}

# ------------------------------------------------------------------------------
# Checks
# ------------------------------------------------------------------------------

run "check_acl_wide_range_warns" {
  command = plan
  variables {
    private_network = null
    public_endpoint = true
    acl_rules       = { wide = { ip = "0.0.0.0/1", description = "Wide" } }
  }
  expect_failures = [check.acl_wide_ranges]
}

run "check_acl_wide_range_silent_with_opt_in" {
  command = plan
  variables {
    private_network     = null
    public_endpoint     = true
    allow_public_access = true
    acl_rules           = { wide = { ip = "0.0.0.0/1", description = "Wide" } }
  }
}

run "check_cluster_mode_without_headroom_warns" {
  command = plan
  variables {
    cluster_size = 3
    private_network = {
      pn_id       = "11111111-2222-3333-4444-555555555555"
      service_ips = ["10.12.1.10/20", "10.12.1.11/20", "10.12.1.12/20"]
    }
  }
  expect_failures = [check.cluster_mode_ip_headroom]
}

run "check_clean_configuration_is_silent" {
  command = plan
}
