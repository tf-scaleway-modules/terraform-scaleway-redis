output "cluster_id" {
  description = "The ID of the Redis cluster."
  value       = module.redis.cluster_id
}

output "cluster_certificate" {
  description = "The public TLS certificate of the Redis cluster."
  value       = module.redis.cluster_certificate
}

output "private_endpoint" {
  description = "Private endpoint of the Redis cluster."
  value       = module.redis.private_endpoint
}

output "public_endpoint" {
  description = "Public endpoint of the Redis cluster."
  value       = module.redis.public_endpoint
}
