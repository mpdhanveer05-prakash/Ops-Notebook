output "container_name" {
  description = "Name of the running container."
  value       = docker_container.web.name
}

output "url" {
  description = "URL on the Docker host."
  value       = "http://localhost:${var.host_port}"
}
