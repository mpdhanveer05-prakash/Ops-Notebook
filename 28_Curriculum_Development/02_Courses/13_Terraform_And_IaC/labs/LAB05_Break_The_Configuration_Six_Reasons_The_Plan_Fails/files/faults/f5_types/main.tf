terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "ports" {
  type        = list(number)
  description = "Host ports for the Brewbase services."
}

resource "local_file" "ports" {
  filename = "${path.module}/out/ports.txt"
  content  = join(",", var.ports)
}
