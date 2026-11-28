# Complete: a Redis cluster on a public endpoint restricted by ACL rules, with
# settings and tags. This is the example applied against a real account before
# a release (README, Compatibility). Use a private network (examples/minimal)
# unless clients really connect from the internet.

variable "admin_password" {
  description = "Admin password of the Redis cluster (8-128 characters with an uppercase letter, a lowercase letter, a digit and a special character). Pass it with TF_VAR_admin_password; it is never stored in the state."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "name" {
  description = "Name of the Redis cluster."
  type        = string
  default     = "tfmod-redis-it-complete"
}

variable "allowed_cidr" {
  description = "IPv4 range in CIDR notation allowed to reach the public endpoint. The default is a documentation range that reaches nothing; set your own address (for example 198.51.100.7/32)."
  type        = string
  default     = "203.0.113.0/24"
}

module "redis" {
  source = "../../"

  name                = var.name
  redis_version       = "8.6.6"
  node_type           = "RED1-MICRO"
  cluster_size        = 1
  tls_enabled         = true
  admin_user          = { name = "admin", password_version = 1 }
  admin_user_password = var.admin_password

  public_endpoint = true
  acl_rules = {
    operator = { ip = var.allowed_cidr, description = "Operator" }
  }

  settings = { maxclients = "1000" }
  tags     = ["env=test", "purpose=module-test"]
}
