terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "marker" {
  filename = "${path.module}/out/marker.txt"
  content  = "stack created\n"
}

# The bootstrap step expects a flag file that nothing creates, so its provisioner fails.
resource "terraform_data" "bootstrap" {
  depends_on = [local_file.marker]

  provisioner "local-exec" {
    command = "test -f ${path.module}/out/ready.flag"
  }
}

resource "local_file" "after" {
  depends_on = [terraform_data.bootstrap]
  filename   = "${path.module}/out/after.txt"
  content    = "bootstrap done\n"
}
