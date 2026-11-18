terraform {
  required_version = ">= 1.9.0"
  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.9"
    }
  }
}

variable "cluster_name" {
  type    = string
  default = "c13lab12-b"
}

# Layer 1: the cluster only. The kubeconfig is written to a file that layer 2 reads by path.
resource "kind_cluster" "this" {
  name            = var.cluster_name
  wait_for_ready  = true
  kubeconfig_path = "${path.module}/kubeconfig"
}

output "kubeconfig_path" {
  value = kind_cluster.this.kubeconfig_path
}
