# Final form after the migration: no fallback, so unencrypted state is refused.
terraform {
  encryption {
    key_provider "pbkdf2" "lab" {
      passphrase = "lab-only-passphrase-1234"
    }

    method "aes_gcm" "lab" {
      keys = key_provider.pbkdf2.lab
    }

    state {
      method   = method.aes_gcm.lab
      enforced = true
    }
  }
}
