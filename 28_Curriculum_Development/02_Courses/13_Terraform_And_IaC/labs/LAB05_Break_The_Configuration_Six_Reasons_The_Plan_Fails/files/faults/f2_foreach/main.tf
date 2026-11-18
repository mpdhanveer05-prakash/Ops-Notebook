terraform {
  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "random_id" "suffix" {
  byte_length = 2
}

resource "local_file" "cfg" {
  for_each = toset(["orders-${random_id.suffix.hex}", "inventory-${random_id.suffix.hex}"])
  filename = "${path.module}/out/${each.key}.conf"
  content  = "service=${each.key}\n"
}
