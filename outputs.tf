# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║                              MODULE OUTPUTS                                  ║
# ║                                                                              ║
# ║  Outputs for the Redis cluster and its endpoints. None carries a secret.     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

output "project_id" {
  description = "The ID of the Scaleway project of the cluster (the provider default project when the project_id input is null)."
  value       = scaleway_redis_cluster.this.project_id
}

output "cluster_id" {
  description = "The ID of the Redis cluster, in the form `<zone>/<uuid>`."
  value       = scaleway_redis_cluster.this.id
}

output "cluster_zone" {
  description = "The zone where the Redis cluster is deployed."
  value       = scaleway_redis_cluster.this.zone
}

output "cluster_certificate" {
  description = "The PEM-encoded public TLS certificate of the cluster, empty when TLS is disabled. Not a secret."
  value       = scaleway_redis_cluster.this.certificate
}

output "public_endpoint" {
  description = "Public endpoint of the cluster (`ips` and `port`), null when it has none."
  value = try({
    ips  = one(scaleway_redis_cluster.this.public_network).ips
    port = one(scaleway_redis_cluster.this.public_network).port
  }, null)
}

output "private_endpoint" {
  description = "Private network endpoint of the cluster (`ips`, `port` and `endpoint_id`), null when it has none."
  value = try({
    ips         = one(scaleway_redis_cluster.this.private_network).ips
    port        = one(scaleway_redis_cluster.this.private_network).port
    endpoint_id = one(scaleway_redis_cluster.this.private_network).endpoint_id
  }, null)
}

output "connection_host" {
  description = "The IP address for connections: the first IP of the private endpoint, else of the public endpoint, else null."
  value = try(
    one(scaleway_redis_cluster.this.private_network).ips[0],
    one(scaleway_redis_cluster.this.public_network).ips[0],
    null
  )
}

output "connection_port" {
  description = "The TCP port matching `connection_host`, null when there is no endpoint."
  value = try(
    one(scaleway_redis_cluster.this.private_network).port,
    one(scaleway_redis_cluster.this.public_network).port,
    null
  )
}
