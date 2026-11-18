terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

variable "pg_conn" {
  type        = string
  description = "Connection string of the PostgreSQL state backend (lab-only credentials)."
  default     = "postgres://postgres:lab-only-password@127.0.0.1:5433/terraform_state?sslmode=disable"
}

# Reads the published outputs of the network stack from its state. This couples this stack to that state's layout.
data "terraform_remote_state" "network" {
  backend = "pg"
  config = {
    conn_str    = var.pg_conn
    schema_name = "network"
  }
}

resource "docker_image" "web" {
  name         = "nginx:1.27-alpine"
  keep_locally = true
}

resource "docker_container" "web" {
  name  = "c13-lab07-web"
  image = docker_image.web.image_id

  networks_advanced {
    name = data.terraform_remote_state.network.outputs.network_name
  }
}
