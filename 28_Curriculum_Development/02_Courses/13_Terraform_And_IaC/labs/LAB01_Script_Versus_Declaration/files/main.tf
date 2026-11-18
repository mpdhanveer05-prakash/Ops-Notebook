# The declarative version: the same three kinds of thing, described as an end result.
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

resource "local_file" "conf" {
  filename = "${path.module}/site/conf/brewbase.conf"
  content  = "listen_port=8080\n"
}

resource "local_file" "motd" {
  filename = "${path.module}/site/motd.txt"
  content  = "Welcome to Brewbase\n"
}

resource "docker_network" "net" {
  name = "c13-lab01-decl"
}
