# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║                              PLAN-TIME CHECKS                                ║
# ║                                                                              ║
# ║  Warnings for legal but risky configurations. They never block the plan.     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

check "acl_wide_ranges" {
  assert {
    condition = var.allow_public_access || alltrue([
      for rule in var.acl_rules :
      rule.ip == "0.0.0.0/0" || tonumber(split("/", rule.ip)[1]) >= 8
    ])
    error_message = "An ACL rule covers a very wide range (prefix shorter than /8, such as 0.0.0.0/1). Restrict it, or set allow_public_access = true to acknowledge it."
  }
}

check "tls_disabled" {
  assert {
    condition     = var.tls_enabled
    error_message = "TLS is disabled: traffic between clients and the cluster is not encrypted. Enable it unless the private network is fully trusted."
  }
}

check "cluster_mode_ip_headroom" {
  assert {
    condition = var.cluster_size < 3 || var.private_network == null || var.private_network.service_ips == null || (
      length(var.private_network.service_ips) > var.cluster_size
    )
    error_message = "Cluster mode with static service_ips and no spare address: the private network of a cluster cannot be edited later, so the cluster cannot be scaled out. Give more addresses than nodes, or use IPAM."
  }
}
