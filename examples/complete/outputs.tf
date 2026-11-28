output "cluster_id" {
  description = "The ID of the Redis cluster."
  value       = module.redis.cluster_id
}

output "cluster_certificate" {
  description = "The public TLS certificate of the Redis cluster."
  value       = module.redis.cluster_certificate
}

output "public_endpoint" {
  description = "Public endpoint of the Redis cluster."
  value       = module.redis.public_endpoint
}

output "connection_host" {
  description = "Host to connect to."
  value       = module.redis.connection_host
}

output "connection_port" {
  description = "Port to connect to."
  value       = module.redis.connection_port
}
