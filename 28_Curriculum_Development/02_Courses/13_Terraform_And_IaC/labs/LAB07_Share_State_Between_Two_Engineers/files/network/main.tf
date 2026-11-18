terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

variable "slow_seconds" {
  type        = number
  default     = 0
  description = "Makes an apply take this long, so that two applies can overlap in the lock demonstration."
}

resource "docker_network" "net" {
  name = "c13-lab07-net"
}

resource "terraform_data" "slow" {
  triggers_replace = [var.slow_seconds]

  provisioner "local-exec" {
    command = "sleep ${var.slow_seconds}"
  }
}

output "network_name" {
  value = docker_network.net.name
}
