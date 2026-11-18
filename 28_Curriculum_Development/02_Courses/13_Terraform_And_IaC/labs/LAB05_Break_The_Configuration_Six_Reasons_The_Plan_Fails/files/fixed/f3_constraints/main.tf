terraform {
  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

module "legacy" {
  source = "./modules/legacy"
}

resource "random_pet" "release" {}
