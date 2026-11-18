variable "environment" {
  type        = string
  description = "Environment name; becomes part of every resource name."

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

variable "image" {
  type        = string
  description = "Container image reference for the service, including a tag."
  default     = "nginx:1.27-alpine"

  validation {
    condition     = !endswith(var.image, ":latest") && can(regex(":", var.image))
    error_message = "image must carry an explicit tag and must not use :latest."
  }
}

variable "host_port" {
  type        = number
  description = "Port published on the Docker host."
  default     = 8080

  validation {
    condition     = var.host_port >= 1024 && var.host_port <= 65535
    error_message = "host_port must be between 1024 and 65535."
  }
}
