output "container_name" {
  description = "Name of the container."
  value       = docker_container.this.name
}

output "container_id" {
  description = "Docker ID of the container."
  value       = docker_container.this.id
}
