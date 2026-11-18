terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# A secret that ends up in state in clear text unless the state is encrypted.
resource "local_sensitive_file" "secret" {
  filename = "${path.module}/secret.txt"
  content  = "top-secret-lab-value"
}
