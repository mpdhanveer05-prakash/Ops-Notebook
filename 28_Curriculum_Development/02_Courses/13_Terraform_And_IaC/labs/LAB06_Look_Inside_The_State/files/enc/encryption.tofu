# OpenTofu-only file: Terraform ignores *.tofu files. Client-side state encryption with a passphrase-derived key.
# The fallback block lets OpenTofu still read the old unencrypted state while it migrates; remove it afterwards.
terraform {
  encryption {
    key_provider "pbkdf2" "lab" {
      passphrase = "lab-only-passphrase-1234"
    }

    method "aes_gcm" "lab" {
      keys = key_provider.pbkdf2.lab
    }

    method "unencrypted" "migrate" {}

    state {
      method = method.aes_gcm.lab

      fallback {
        method = method.unencrypted.migrate
      }
    }
  }
}
