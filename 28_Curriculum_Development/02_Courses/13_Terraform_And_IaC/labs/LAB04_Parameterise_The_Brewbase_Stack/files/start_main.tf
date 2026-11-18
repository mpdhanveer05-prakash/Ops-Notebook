# Starting point (given): the stack from LAB03, with everything hard-coded. Your job is to parameterise it (README step 2).
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

resource "docker_network" "net" {
  name = "c13-lab04-dev-net"
}

resource "docker_image" "db" {
  name         = "postgres:17-alpine"
  keep_locally = true
}

resource "docker_image" "cache" {
  name         = "valkey/valkey:8-alpine"
  keep_locally = true
}

resource "docker_image" "web" {
  name         = "nginx:1.27-alpine"
  keep_locally = true
}

resource "docker_container" "db" {
  name  = "c13-lab04-dev-db-1"
  image = docker_image.db.image_id
  env   = ["POSTGRES_USER=brewbase", "POSTGRES_DB=brewbase", "POSTGRES_PASSWORD=lab-only-password"]

  networks_advanced {
    name = docker_network.net.name
  }
}

resource "docker_container" "cache" {
  name  = "c13-lab04-dev-cache-1"
  image = docker_image.cache.image_id

  networks_advanced {
    name = docker_network.net.name
  }
}

resource "docker_container" "web" {
  name  = "c13-lab04-dev-web-1"
  image = docker_image.web.image_id

  ports {
    internal = 80
    external = 8084
  }

  networks_advanced {
    name = docker_network.net.name
  }
}
