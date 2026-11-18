# L10 Knowledge Check — Solution

**Q1:** AES-256 (Advanced Encryption Standard, 256-bit key).

**Q2:** `ansible-vault encrypt_string 'value' --name 'vault_varname'` — outputs a `!vault |` block ready to paste into YAML.

**Q3:** Different passwords per environment. Dev team can't decrypt prod secrets. Each `--vault-id` maps a label to a password source.

**Q4:** `no_log: true` suppresses all output: task arguments, stdout, stderr, diff. Task still runs; you just see `censored` in the log.

**Q5:** `ansible.cfg` is in git. If the vault_password_file path is there, anyone reading that file knows where the vault password lives — and if they also have filesystem access, they can read the vault password and decrypt all secrets.

**Q6:** The plain file contains a reference: `db_password: "{{ vault_db_password }}"`. The encrypted file contains the actual value: `vault_db_password: thesecret`.

**Q7:** `diff: false` on the template task.

**Q8:** `community.hashi_vault` — plugin name: `community.hashi_vault.hashi_vault`.
