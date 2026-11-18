output "summary" {
  description = "What was created, for humans and for other configurations."
  value = {
    environment = var.environment
    containers  = sort([for c in docker_container.svc : c.name])
    published   = { for k, i in local.instances : k => i.port if i.port != null }
    env_file    = local_file.env.filename
  }
}

output "connection_string" {
  description = "Contains the database password, so it is marked sensitive."
  value       = "postgres://brewbase:${var.db_password}@${local.prefix}-db-1:5432/brewbase"
  sensitive   = true
}
