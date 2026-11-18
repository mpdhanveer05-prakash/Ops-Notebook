terraform {
  required_version = ">= 1.9.0"
  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.9"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.17"
    }
  }
}

variable "cluster_name" {
  type    = string
  default = "c13lab12"
}

resource "kind_cluster" "this" {
  name           = var.cluster_name
  wait_for_ready = true
}

# Anti-pattern under study: providers configured from the attributes of a resource in the same configuration.
provider "kubernetes" {
  host                   = kind_cluster.this.endpoint
  cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
  client_certificate     = kind_cluster.this.client_certificate
  client_key             = kind_cluster.this.client_key
}

provider "helm" {
  kubernetes {
    host                   = kind_cluster.this.endpoint
    cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
    client_certificate     = kind_cluster.this.client_certificate
    client_key             = kind_cluster.this.client_key
  }
}

resource "kubernetes_namespace_v1" "platform" {
  metadata {
    name = "platform"
  }
}

resource "helm_release" "addon_echo" {
  name      = "addon-echo"
  namespace = kubernetes_namespace_v1.platform.metadata[0].name
  chart     = "${path.module}/../charts/addon-echo"
  wait      = true
}
