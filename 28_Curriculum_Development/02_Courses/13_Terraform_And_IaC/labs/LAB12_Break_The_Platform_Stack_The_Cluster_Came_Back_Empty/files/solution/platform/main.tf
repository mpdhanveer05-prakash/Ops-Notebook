terraform {
  required_version = ">= 1.9.0"
  required_providers {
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

variable "kubeconfig_path" {
  type        = string
  description = "Path to the kubeconfig written by the cluster layer (a plain string, known at plan time)."
  default     = "../cluster/kubeconfig"
}

# Layer 2: providers read a file path, never an attribute of a resource in this configuration.
provider "kubernetes" {
  config_path = var.kubeconfig_path
}

provider "helm" {
  kubernetes {
    config_path = var.kubeconfig_path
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

# Hand-off: Terraform creates the namespace and a record of where the GitOps agent should sync from.
# Brewbase itself is deployed by the agent (stand-in: kubectl apply -f gitops/brewbase-web.yaml).
resource "kubernetes_namespace_v1" "brewbase" {
  metadata {
    name = "brewbase"
  }
}

resource "kubernetes_config_map_v1" "gitops_bootstrap" {
  metadata {
    name      = "gitops-bootstrap"
    namespace = kubernetes_namespace_v1.platform.metadata[0].name
  }

  data = {
    repo_url = "https://example.invalid/brewbase/deploy.git"
    path     = "environments/dev"
  }
}
