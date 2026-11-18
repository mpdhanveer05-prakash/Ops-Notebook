variable "name" {
  type        = string
  description = "Container name. Lower-case letters, digits and hyphens."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.name))
    error_message = "name must start with a letter and contain only lower-case letters, digits and hyphens."
  }
}

variable "image" {
  type        = string
  description = "Image reference with a pinned tag, for example nginx:1.27-alpine."

  validation {
    condition     = !endswith(var.image, ":latest")
    error_message = "Pin the image tag: ':latest' is not reproducible."
  }
}

variable "network" {
  type        = string
  description = "Name of the Docker network to attach the container to."
}

variable "env" {
  type        = list(string)
  default     = []
  description = "Environment variables as KEY=VALUE strings."
}

variable "port" {
  type        = number
  default     = null
  description = "Host port published for container port 80. null publishes nothing."
}

variable "labels" {
  type        = map(string)
  default     = {}
  description = "Extra labels. The module always adds managed-by=brewbase-service."
}

variable "health_test" {
  type        = list(string)
  default     = null
  description = "Docker health check command, for example [\"CMD\", \"valkey-cli\", \"ping\"]. null disables the check."
}

variable "memory_mb" {
  type        = number
  default     = null
  description = "Memory limit in MB. null means no limit (added in v1.1.0)."

  validation {
    condition     = var.memory_mb == null || var.memory_mb >= 16
    error_message = "memory_mb must be at least 16 when set."
  }
}
