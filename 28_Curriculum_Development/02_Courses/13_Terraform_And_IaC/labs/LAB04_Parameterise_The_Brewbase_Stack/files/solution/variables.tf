variable "environment" {
  type        = string
  description = "Environment name; used in every resource name so that stacks can coexist."

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}

variable "services" {
  type = map(object({
    image    = string
    port     = optional(number)
    env      = optional(map(string), {})
    replicas = optional(number, 1)
  }))
  description = "Service name to settings. port is the host port of the first replica (null means not published)."

  validation {
    condition     = alltrue([for s in values(var.services) : s.replicas >= 1 && s.replicas <= 5])
    error_message = "replicas must be between 1 and 5 for every service."
  }

  validation {
    condition     = alltrue([for s in values(var.services) : !endswith(s.image, ":latest")])
    error_message = "Pin image tags: ':latest' is not allowed."
  }
}

variable "db_password" {
  type        = string
  description = "Throwaway database password for the local lab."
  default     = "lab-only-password"
  sensitive   = true
}
