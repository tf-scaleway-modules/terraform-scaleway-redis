# Minimal: a standalone Redis cluster on a private network (IPAM), TLS on.

variable "admin_password" {
  description = "Admin password of the Redis cluster (8-128 characters with an uppercase letter, a lowercase letter, a digit and a special character). Pass it with TF_VAR_admin_password; it is never stored in the state."
  type        = string
  sensitive   = true
  ephemeral   = true
}

resource "scaleway_vpc_private_network" "this" {
  name = "redis-minimal"
}

module "redis" {
  source = "../../"

  name                = "redis-minimal"
  redis_version       = "8.6.6"
  node_type           = "RED1-MICRO"
  admin_user          = { name = "admin" }
  admin_user_password = var.admin_password
  private_network     = { pn_id = scaleway_vpc_private_network.this.id }
}
