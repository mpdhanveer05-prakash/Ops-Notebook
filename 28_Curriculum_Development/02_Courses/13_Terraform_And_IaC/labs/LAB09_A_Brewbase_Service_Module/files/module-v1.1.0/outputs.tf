output "container_name" {
  description = "Name of the container."
  value       = docker_container.this.name
}

output "container_id" {
  description = "Docker ID of the container."
  value       = docker_container.this.id
}

output "image_id" {
  description = "ID of the image the container runs (added in v1.1.0)."
  value       = docker_image.this.image_id
}
