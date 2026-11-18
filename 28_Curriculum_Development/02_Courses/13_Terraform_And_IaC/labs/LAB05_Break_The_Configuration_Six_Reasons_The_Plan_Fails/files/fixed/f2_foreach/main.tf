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

# The keys are literals (known at plan time); the random part moves into the value.
resource "local_file" "cfg" {
  for_each = toset(["orders", "inventory"])
  filename = "${path.module}/out/${each.key}-${random_id.suffix.hex}.conf"
  content  = "service=${each.key}\n"
}
