output "cluster_id" {
  description = "The ID of the Redis cluster."
  value       = module.redis.cluster_id
}

output "private_endpoint" {
  description = "Private endpoint of the Redis cluster."
  value       = module.redis.private_endpoint
}
