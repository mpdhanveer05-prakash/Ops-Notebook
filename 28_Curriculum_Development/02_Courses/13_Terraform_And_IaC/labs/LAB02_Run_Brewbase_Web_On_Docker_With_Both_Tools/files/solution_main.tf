terraform {
  required_version = ">= 1.6.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

provider "docker" {}

variable "host_port" {
  type        = number
  description = "Port on the host that forwards to the web container."
  default     = 8082
}

resource "local_file" "index" {
  filename = "${path.module}/site/index.html"
  content  = "<h1>Brewbase web (stand-in)</h1>\n"
}

resource "docker_image" "web" {
  name         = "nginx:1.27-alpine"
  keep_locally = true
}

resource "docker_container" "web" {
  name  = "c13-lab02-web"
  image = docker_image.web.image_id

  ports {
    internal = 80
    external = var.host_port
  }

  volumes {
    host_path      = abspath("${path.module}/site")
    container_path = "/usr/share/nginx/html"
    read_only      = true
  }

  # The bind-mounted folder is created by local_file.index; nothing in this block references it,
  # so the order must be stated explicitly.
  depends_on = [local_file.index]
}

output "url" {
  value = "http://localhost:${var.host_port}"
}
